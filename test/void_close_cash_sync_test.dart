import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/data/local/db/app_database.dart';
import 'package:valet_handheld_pos/data/remote/dashboard_api.dart';
import 'package:valet_handheld_pos/data/remote/transactions_api.dart';
import 'package:valet_handheld_pos/data/services/close_cash_purge_service.dart';
import 'package:valet_handheld_pos/data/services/parking_layout_service.dart';
import 'package:valet_handheld_pos/data/services/rate_fetch_service.dart';
import 'package:valet_handheld_pos/data/services/rate_service.dart';
import 'package:valet_handheld_pos/data/services/ticket_service.dart';

void main() {
  late AppDatabase db;
  late TicketService tickets;
  late CloseCashPurgeService purge;

  const shiftId = 'shift-1';
  const ticketId = 'TKT-VOID-1';
  const now = '2026-06-08T08:00:00.000Z';

  setUp(() {
    db = AppDatabase.memory();
    final dio = Dio();
    final parkingLayout = ParkingLayoutService(db);
    final rateFetch = RateFetchService(db, dio, parkingLayout);
    final rateService = RateService(db);
    tickets = TicketService(
      db,
      dio,
      TransactionsApi(dio),
      DashboardApi(dio),
      rateService,
      rateFetch,
      parkingLayout,
    );
    purge = CloseCashPurgeService(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedExpressTicket({
    String? serverTicketId,
    String syncStatus = 'pending',
    String? vrNo = '203599',
  }) async {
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
            plateNumber: 'LAJ8958',
            vehicleBrand: '',
            vehicleColor: '',
            vehicleType: '',
            cellphoneNumber: '',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: now,
            checkOutAt: Value(now),
            fee: const Value(120.0),
            status: 'completed',
            syncStatus: syncStatus,
            createdAt: now,
            isExpressCashier: const Value(true),
            vrNo: Value(vrNo),
            serverTicketId: serverTicketId == null
                ? const Value.absent()
                : Value(serverTicketId),
          ),
        );
  }

  test('void never-uploaded ticket settles to synced after local-only flush',
      () async {
    await seedExpressTicket();
    await db.into(db.syncQueue).insert(
          SyncQueueCompanion.insert(
            id: 'q-checkin',
            operation: 'checkin',
            queueTableName: 'tickets',
            recordId: ticketId,
            payload: '{}',
            syncStatus: 'pending',
            createdAt: now,
          ),
        );

    final result =
        await tickets.voidExpressTicket(localTicketId: ticketId);
    expect(result, ExpressVoidResult.queuedForSync);

    final afterVoid = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(afterVoid.status, 'void');
    expect(afterVoid.syncStatus, 'pending');
    expect(await purge.countPendingSyncTicketsForUser('user-1'), 1);

    final voidRows = (await (db.select(db.syncQueue)
              ..where((q) => q.recordId.equals(ticketId)))
            .get())
        .where((q) => q.operation == 'void' && q.syncStatus == 'pending')
        .toList();
    expect(voidRows, hasLength(1));

    await tickets.syncPendingVoidsBatch(voidRows, 'token');

    final settled = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(settled.status, 'void');
    expect(settled.syncStatus, 'synced');
    expect(await purge.countPendingSyncTicketsForUser('user-1'), 0);

    final pendingVoids = (await (db.select(db.syncQueue)
              ..where((q) => q.recordId.equals(ticketId)))
            .get())
        .where(
          (q) =>
              q.operation == 'void' &&
              (q.syncStatus == 'pending' || q.syncStatus == 'failed'),
        )
        .toList();
    expect(pendingVoids, isEmpty);
  });

  test('stub online void of server-backed ticket marks ticket synced', () async {
    await seedExpressTicket(
      serverTicketId: '00000000-0000-4000-8000-000000000001',
      syncStatus: 'synced',
    );

    // Drive settle via batch void (stub API) after local void pending state.
    await tickets.enqueueTicketVoid(
      localTicketId: ticketId,
      serverTicketId: '00000000-0000-4000-8000-000000000001',
      reason: 'wrong vr',
    );
    await (db.update(db.tickets)..where((t) => t.id.equals(ticketId))).write(
      const TicketsCompanion(
        status: Value('void'),
        syncStatus: Value('pending'),
      ),
    );

    final voidRows = (await (db.select(db.syncQueue)
              ..where((q) => q.recordId.equals(ticketId)))
            .get())
        .where((q) => q.operation == 'void' && q.syncStatus == 'pending')
        .toList();
    expect(voidRows, hasLength(1));

    final synced = await tickets.syncPendingVoidsBatch(voidRows, 'token');
    expect(synced, 1);

    final settled = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(settled.status, 'void');
    expect(settled.syncStatus, 'synced');
    expect(await purge.countPendingSyncTicketsForUser('user-1'), 0);
  });
}
