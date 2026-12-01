import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:valet_handheld_pos/core/routing/router_refresh_notifier.dart';
import 'package:valet_handheld_pos/core/storage/prefs_keys.dart';
import 'package:valet_handheld_pos/data/local/db/app_database.dart';
import 'package:valet_handheld_pos/data/remote/auth_api.dart';
import 'package:valet_handheld_pos/data/repositories/auth_repository.dart';
import 'package:valet_handheld_pos/data/services/parking_layout_service.dart';
import 'package:valet_handheld_pos/data/services/rate_fetch_service.dart';
import 'package:valet_handheld_pos/data/services/rate_service.dart';
import 'package:valet_handheld_pos/data/remote/dashboard_api.dart';
import 'package:valet_handheld_pos/data/remote/transactions_api.dart';
import 'package:valet_handheld_pos/data/services/shift_service.dart';
import 'package:valet_handheld_pos/data/services/ticket_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AuthRepository', () {
    late AppDatabase db;
    late AuthRepository repo;
    late ShiftService shifts;

    setUp(() async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({PrefsKeys.deviceId: 'dev-1'});
      db = AppDatabase.memory();
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await db
          .into(db.deviceInfo)
          .insert(
            DeviceInfoCompanion.insert(
              deviceId: 'dev-1',
              branch: const Value('Test Branch'),
              area: const Value('Area 1'),
              registeredAt: now,
            ),
          );
      final api = AuthApi(Dio());
      final refresh = RouterRefreshNotifier();
      final dio = Dio();
      final parkingLayout = ParkingLayoutService(db);
      final tickets = TicketService(
        db,
        dio,
        TransactionsApi(dio),
        DashboardApi(dio),
        RateService(db),
        RateFetchService(db, dio, parkingLayout),
        parkingLayout,
      );
      shifts = ShiftService(
        db,
        dio,
        ticketService: tickets,
        onShiftMutated: refresh.notifyAuthChanged,
      );
      final rates = RateService(db);
      final rateFetch = RateFetchService(db, dio, parkingLayout);
      repo = AuthRepository(
        db,
        api,
        refresh,
        shifts,
        rates,
        rateFetch,
        DashboardApi(dio),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'loginOnline creates active session and offline account row',
      () async {
        await repo.loginOnline(email: 'a@test.com', password: 'secret');
        final s = await repo.getActiveSession();
        expect(s, isNotNull);
        expect(s!.isActive, true);
        expect(s.authToken, isNotEmpty);
        final acct = await repo.offlineAccountById(s.userId);
        expect(acct, isNotNull);
        expect(acct!.email, 'a@test.com');
      },
    );

    test(
      'logoutOnly sets is_active, logout_at, and clears auth token',
      () async {
        await repo.loginOnline(email: 'b@test.com', password: 'secret');
        await repo.logoutOnly(deviceId: 'dev-1');
        expect(await repo.getActiveSession(), isNull);
        final rows = await db.select(db.sessions).get();
        expect(rows.length, 1);
        expect(rows.single.isActive, false);
        expect(rows.single.logoutAt, isNotNull);
        expect(rows.single.authToken, isNull);
      },
    );

    test(
      'confirmCloseCash ends session; shift is closed via ShiftService',
      () async {
        await repo.loginOnline(email: 'c@test.com', password: 'secret');
        final session = await repo.getActiveSession();
        expect(session, isNotNull);
        await repo.recordOpenCash(
          localUserId: session!.userId,
          sessionId: session.id,
          openingFloat: 100,
        );
        final uid = await shifts.shiftUserIdForLocalAccount(session.userId);
        final openBefore = await shifts.getActiveShift(uid);
        expect(openBefore, isNotNull);

        await shifts.closeActiveShiftForLocalUser(session.userId, 100);

        await repo.confirmCloseCash(
          localUserId: session.userId,
          closingFloat: 100,
        );

        expect(await shifts.getActiveShift(uid), isNull);
        expect(await repo.getActiveSession(), isNull);

        final shiftRows = await db.select(db.shifts).get();
        expect(shiftRows, isNotEmpty);
        expect(shiftRows.single.status, 'closed');
        expect(shiftRows.single.closingCash, closeTo(100.0, 0.001));
      },
    );

    test('loginOffline fails when no offline account', () async {
      expect(
        () => repo.loginOffline(email: 'x@test.com', password: 'p'),
        throwsA(isA<StateError>()),
      );
    });

    group('is_open_cash (applyServerOpenCashFlag)', () {
      Future<int> seedLocalUser() async {
        await repo.loginOnline(email: 'cash@test.com', password: 'secret');
        final session = await repo.getActiveSession();
        expect(session, isNotNull);
        return session!.userId;
      }

      test('stub login (is_open_cash false) routes to open cash', () async {
        final localUserId = await seedLocalUser();
        final route = await repo.shiftRouteForLocalUser(localUserId);
        expect(route, '/cash/open');
      });

      test(
        'is_open_cash true with empty local shifts creates open shift',
        () async {
          final localUserId = await seedLocalUser();
          await (db.delete(db.shifts)).go();

          await repo.applyServerOpenCashFlag(
            localUserId: localUserId,
            isOpenCash: true,
          );

          final route = await repo.shiftRouteForLocalUser(localUserId);
          expect(route, '/dashboard');
          final uid = await shifts.shiftUserIdForLocalAccount(localUserId);
          expect(await shifts.getActiveShift(uid), isNotNull);
        },
      );

      test(
        'is_open_cash false clears local open shift after logout-only resume',
        () async {
          final localUserId = await seedLocalUser();
          await repo.recordOpenCash(
            localUserId: localUserId,
            sessionId: (await repo.getActiveSession())!.id,
            openingFloat: 200,
          );
          expect(await repo.shiftRouteForLocalUser(localUserId), '/dashboard');

          final uid = await shifts.shiftUserIdForLocalAccount(localUserId);
          final open = await shifts.getActiveShift(uid);
          expect(open, isNotNull);
          final shiftId = open!.id;
          await (db.update(db.shifts)..where((s) => s.id.equals(shiftId))).write(
                const ShiftsCompanion(syncStatus: Value('synced')),
              );
          await (db.delete(db.syncQueue)
                ..where(
                  (q) =>
                      q.queueTableName.equals('shifts') &
                      q.operation.equals('create') &
                      q.recordId.equals(shiftId),
                ))
              .go();

          await repo.applyServerOpenCashFlag(
            localUserId: localUserId,
            isOpenCash: false,
          );

          expect(await repo.shiftRouteForLocalUser(localUserId), '/cash/open');
        },
      );

      test(
        'is_open_cash false preserves pending local open shift (offline open cash)',
        () async {
          final localUserId = await seedLocalUser();
          final uid = await shifts.shiftUserIdForLocalAccount(localUserId);
          const pendingShiftId = 'offline-open-shift';
          const now = '2026-07-04T06:06:39.000Z';
          await db.into(db.shifts).insert(
                ShiftsCompanion.insert(
                  id: pendingShiftId,
                  userId: uid,
                  branchId: 'branch-1',
                  openedAt: now,
                  openingFloat: 1000,
                  status: 'open',
                  syncStatus: 'pending',
                  createdAt: now,
                ),
              );

          await repo.applyServerOpenCashFlag(
            localUserId: localUserId,
            isOpenCash: false,
          );

          final open = await shifts.getActiveShift(uid);
          expect(open?.id, pendingShiftId);
          expect(open?.syncStatus, 'pending');
          expect(await repo.shiftRouteForLocalUser(localUserId), '/dashboard');
        },
      );

      test(
        'is_open_cash false preserves open shift when create queue still pending (zero float)',
        () async {
          final localUserId = await seedLocalUser();
          final uid = await shifts.shiftUserIdForLocalAccount(localUserId);
          const pendingShiftId = 'offline-open-zero';
          const now = '2026-07-08T00:19:55.968109Z';
          await db.into(db.shifts).insert(
                ShiftsCompanion.insert(
                  id: pendingShiftId,
                  userId: uid,
                  branchId: 'branch-1',
                  openedAt: now,
                  openingFloat: 0,
                  status: 'open',
                  syncStatus: 'synced',
                  createdAt: now,
                ),
              );
          await db.into(db.syncQueue).insert(
                SyncQueueCompanion.insert(
                  id: 'q-create',
                  operation: 'create',
                  queueTableName: 'shifts',
                  recordId: pendingShiftId,
                  payload: '{}',
                  syncStatus: 'pending',
                  createdAt: now,
                ),
              );

          await repo.applyServerOpenCashFlag(
            localUserId: localUserId,
            isOpenCash: false,
          );

          final open = await shifts.getActiveShift(uid);
          expect(open?.id, pendingShiftId);
          expect(open?.status, 'open');
        },
      );

      test(
        'is_open_cash true does not duplicate existing local open shift',
        () async {
          final localUserId = await seedLocalUser();
          await repo.recordOpenCash(
            localUserId: localUserId,
            sessionId: (await repo.getActiveSession())!.id,
            openingFloat: 150,
          );
          final uid = await shifts.shiftUserIdForLocalAccount(localUserId);
          final before = await shifts.getActiveShift(uid);

          await repo.applyServerOpenCashFlag(
            localUserId: localUserId,
            isOpenCash: true,
          );

          final after = await shifts.getActiveShift(uid);
          expect(after?.id, before?.id);
          final allOpen = await (db.select(
            db.shifts,
          )..where((s) => s.status.equals('open'))).get();
          expect(allOpen, hasLength(1));
        },
      );
    });
  });
}
