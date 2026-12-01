import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/core/routing/router_refresh_notifier.dart';
import 'package:valet_handheld_pos/data/local/db/app_database.dart';
import 'package:valet_handheld_pos/data/remote/auth_api.dart';
import 'package:valet_handheld_pos/data/remote/dashboard_api.dart';
import 'package:valet_handheld_pos/data/remote/transactions_api.dart';
import 'package:valet_handheld_pos/data/repositories/auth_repository.dart';
import 'package:valet_handheld_pos/data/services/parking_layout_service.dart';
import 'package:valet_handheld_pos/data/services/rate_fetch_service.dart';
import 'package:valet_handheld_pos/data/services/rate_service.dart';
import 'package:valet_handheld_pos/data/services/shift_service.dart';
import 'package:valet_handheld_pos/data/services/ticket_service.dart';
import 'package:valet_handheld_pos/features/sync/domain/pending_sync_item.dart';
import 'package:valet_handheld_pos/features/sync/state/sync_cubit.dart';

void main() {
  group('PendingSyncItem.resolveDisplayReason', () {
    test('prefers stored API error over live blocker', () {
      final reason = PendingSyncItem.resolveDisplayReason(
        status: PendingSyncItemStatus.failed,
        storedReason: 'Already exists',
        isOrphan: false,
        liveBlocker: 'No internet connection.',
      );
      expect(reason, 'Already exists');
    });

    test('uses live blocker for pending without stored error', () {
      final reason = PendingSyncItem.resolveDisplayReason(
        status: PendingSyncItemStatus.pending,
        storedReason: null,
        isOrphan: false,
        liveBlocker: 'No internet connection.',
      );
      expect(reason, 'No internet connection.');
    });

    test('defaults failed without stored error', () {
      final reason = PendingSyncItem.resolveDisplayReason(
        status: PendingSyncItemStatus.failed,
        storedReason: '  ',
        isOrphan: false,
        liveBlocker: null,
      );
      expect(reason, 'Sync failed');
    });

    test('orphan default when no blocker', () {
      final reason = PendingSyncItem.resolveDisplayReason(
        status: PendingSyncItemStatus.pending,
        storedReason: null,
        isOrphan: true,
        liveBlocker: null,
      );
      expect(reason, 'Not queued for sync');
    });
  });

  group('SyncCubit reason persistence and remove', () {
    late AppDatabase db;
    late SyncCubit syncCubit;

    const shiftId = 'shift-1';
    const ticketId = 'TKT-1';
    const now = '2026-06-08T08:00:00.000Z';

    setUp(() {
      db = AppDatabase.memory();
      final dio = Dio();
      final parkingLayout = ParkingLayoutService(db);
      final rateFetch = RateFetchService(db, dio, parkingLayout);
      final rateService = RateService(db);
      final tickets = TicketService(
        db,
        dio,
        TransactionsApi(dio),
        DashboardApi(dio),
        rateService,
        rateFetch,
        parkingLayout,
      );
      final shifts = ShiftService(db, dio, ticketService: tickets);
      final auth = AuthRepository(
        db,
        AuthApi(dio),
        RouterRefreshNotifier(),
        shifts,
        rateService,
        rateFetch,
        DashboardApi(dio),
      );
      syncCubit = SyncCubit(
        database: db,
        dio: dio,
        authRepository: auth,
        ticketService: tickets,
      );
    });

    tearDown(() async {
      await syncCubit.close();
      await db.close();
    });

    test('fromQueueRow maps lastError into reason', () {
      final row = SyncQueueData(
        id: 'q1',
        operation: 'checkin',
        queueTableName: 'tickets',
        recordId: ticketId,
        payload: '{}',
        syncStatus: 'failed',
        retryCount: 1,
        lastError: 'VR number already exists',
        createdAt: now,
      );
      final item = PendingSyncItem.fromQueueRow(row);
      expect(item.reason, 'VR number already exists');
      expect(item.status, PendingSyncItemStatus.failed);
      expect(item.recordId, ticketId);
      expect(item.queueTableName, 'tickets');
    });

    test('reasonFromSyncError extracts API message', () {
      expect(
        SyncCubit.reasonFromSyncError(
          TransactionsApiException('Already exists', statusCode: 409),
        ),
        'Already exists',
      );
    });

    test('removeUnsyncedItem deletes ticket queue rows and local ticket',
        () async {
      await db.into(db.shifts).insert(
            ShiftsCompanion.insert(
              id: shiftId,
              userId: 'user-1',
              branchId: 'branch-1',
              openedAt: now,
              openingFloat: 100,
              status: 'open',
              syncStatus: 'synced',
              createdAt: now,
            ),
          );
      await db.into(db.tickets).insert(
            TicketsCompanion.insert(
              id: ticketId,
              shiftId: shiftId,
              userId: 'user-1',
              branchId: 'branch-1',
              plateNumber: 'ABC123',
              vehicleBrand: 'Toyota',
              vehicleColor: 'Black',
              vehicleType: 'sedan',
              cellphoneNumber: '09171234567',
              damageMarkers: '[]',
              personalBelongings: '[]',
              checkInAt: now,
              status: 'parked',
              syncStatus: 'pending',
              createdAt: now,
            ),
          );
      await db.into(db.syncQueue).insert(
            SyncQueueCompanion.insert(
              id: 'q-checkin',
              operation: 'checkin',
              queueTableName: 'tickets',
              recordId: ticketId,
              payload: '{}',
              syncStatus: 'failed',
              createdAt: now,
              lastError: const Value('Already exists'),
            ),
          );

      final items = await syncCubit.listUnsyncedItems();
      final item = items.singleWhere((i) => i.id == 'q-checkin');
      expect(item.reason, 'Already exists');

      await syncCubit.removeUnsyncedItem(item);

      final queueLeft = await (db.select(db.syncQueue)
            ..where((q) => q.recordId.equals(ticketId)))
          .get();
      expect(queueLeft, isEmpty);
      final ticket = await (db.select(db.tickets)
            ..where((t) => t.id.equals(ticketId)))
          .getSingleOrNull();
      expect(ticket, isNull);
    });

    test('removeUnsyncedItem for shift deletes queue only', () async {
      await db.into(db.shifts).insert(
            ShiftsCompanion.insert(
              id: shiftId,
              userId: 'user-1',
              branchId: 'branch-1',
              openedAt: now,
              openingFloat: 100,
              status: 'open',
              syncStatus: 'pending',
              createdAt: now,
            ),
          );
      await db.into(db.syncQueue).insert(
            SyncQueueCompanion.insert(
              id: 'q-shift',
              operation: 'create',
              queueTableName: 'shifts',
              recordId: shiftId,
              payload: '{}',
              syncStatus: 'pending',
              createdAt: now,
            ),
          );

      final items = await syncCubit.listUnsyncedItems();
      final item = items.singleWhere((i) => i.id == 'q-shift');
      await syncCubit.removeUnsyncedItem(item);

      final queueLeft = await (db.select(db.syncQueue)
            ..where((q) => q.id.equals('q-shift')))
          .get();
      expect(queueLeft, isEmpty);
      final shift = await (db.select(db.shifts)
            ..where((s) => s.id.equals(shiftId)))
          .getSingleOrNull();
      expect(shift, isNotNull);
    });
  });
}
