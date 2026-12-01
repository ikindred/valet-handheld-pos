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
import 'package:valet_handheld_pos/features/sync/state/sync_cubit.dart';
import 'package:valet_handheld_pos/features/sync/state/sync_state.dart';

void main() {
  late AppDatabase db;
  late SyncCubit syncCubit;
  late TicketService ticketService;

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
    ticketService = tickets;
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

  Future<void> seedSyncedTicketWithPendingQueue() async {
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
            status: 'completed',
            syncStatus: 'synced',
            createdAt: now,
            checkOutAt: Value(now),
            fee: const Value(50.0),
          ),
        );
    await db.into(db.syncQueue).insert(
          SyncQueueCompanion.insert(
            id: 'q-orphan-checkout',
            operation: 'checkout/finalize',
            queueTableName: 'tickets',
            recordId: ticketId,
            payload: '{}',
            syncStatus: 'pending',
            createdAt: now,
          ),
        );
  }

  test('reconcile orphan queue does not clear checkout/finalize rows', () async {
    await seedSyncedTicketWithPendingQueue();

    expect(await syncCubit.pendingCount(), 1);

    await db.customStatement(
      '''
UPDATE sync_queue
SET sync_status = 'synced'
WHERE sync_status IN ('pending', 'failed')
  AND operation != 'checkout/finalize'
  AND (
    (table_name = 'tickets' AND record_id IN (
      SELECT id FROM tickets WHERE sync_status = 'synced'
    ))
    OR (table_name = 'shifts' AND record_id IN (
      SELECT id FROM shifts WHERE sync_status = 'synced'
    ))
  )
''',
    );

    expect(await syncCubit.pendingCount(), 1);
    final row = await (db.select(db.syncQueue)
          ..where((q) => q.id.equals('q-orphan-checkout')))
        .getSingle();
    expect(row.syncStatus, 'pending');
    expect(row.operation, 'checkout/finalize');
  });

  test('flush reconciles pending ticket that already has server_ticket_id', () async {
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
            plateNumber: 'ABC12345',
            vehicleBrand: 'Toyota',
            vehicleColor: 'Black',
            vehicleType: 'sedan',
            cellphoneNumber: '09171234567',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: now,
            status: 'completed',
            syncStatus: 'pending',
            createdAt: now,
            checkOutAt: Value(now),
            fee: const Value(120.0),
            serverTicketId: const Value('server-uuid-1'),
          ),
        );

    await syncCubit.flush();

    final ticket = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(ticket.syncStatus, 'synced');
  });

  test('flush clears orphan shift-create queue when shift already synced', () async {
    await db.into(db.shifts).insert(
          ShiftsCompanion.insert(
            id: shiftId,
            userId: 'user-1',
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
            id: 'q-shift-create',
            operation: 'create',
            queueTableName: 'shifts',
            recordId: shiftId,
            payload: '{}',
            syncStatus: 'failed',
            createdAt: now,
          ),
        );

    expect(await syncCubit.failedCount(), 1);

    await syncCubit.flush();

    expect(await syncCubit.failedCount(), 0);
    expect(await syncCubit.pendingCount(), 0);
    final shift = await (db.select(db.shifts)
          ..where((s) => s.id.equals(shiftId)))
        .getSingle();
    expect(shift.syncStatus, 'synced');
  });

  test('reconcileResumedShiftCreates leaves offline pending shift unchanged',
      () async {
    await db.into(db.shifts).insert(
          ShiftsCompanion.insert(
            id: shiftId,
            userId: 'user-1',
            branchId: 'branch-1',
            openedAt: now,
            openingFloat: 0,
            status: 'open',
            syncStatus: 'pending',
            createdAt: now,
          ),
        );
    await db.into(db.syncQueue).insert(
          SyncQueueCompanion.insert(
            id: 'q-shift-create',
            operation: 'create',
            queueTableName: 'shifts',
            recordId: shiftId,
            payload: '{}',
            syncStatus: 'pending',
            createdAt: now,
          ),
        );

    await db.customStatement(
      '''
UPDATE sync_queue
SET sync_status = 'synced'
WHERE table_name = 'shifts'
  AND operation = 'create'
  AND sync_status IN ('pending', 'failed')
  AND record_id IN (
    SELECT id FROM shifts
    WHERE status = 'open' AND sync_status = 'synced'
  )
''',
    );

    final shift = await (db.select(db.shifts)
          ..where((s) => s.id.equals(shiftId)))
        .getSingle();
    expect(shift.syncStatus, 'pending');
    final queue = await (db.select(db.syncQueue)
          ..where((q) => q.id.equals('q-shift-create')))
        .getSingle();
    expect(queue.syncStatus, 'pending');
  });

  test('reconcileOrphanPendingTickets enqueues express check-in', () async {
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
            plateNumber: 'DNV3170',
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
            syncStatus: 'pending',
            createdAt: now,
            isExpressCashier: const Value(true),
            vrNo: const Value('EP432624'),
          ),
        );

    expect(await ticketService.countOrphanPendingTickets(), 1);
    expect(await syncCubit.pendingCount(), 1);

    final enqueued = await ticketService.reconcileOrphanPendingTickets();
    expect(enqueued, 1);
    expect(await ticketService.countOrphanPendingTickets(), 0);

    final queueRows = await (db.select(db.syncQueue)
          ..where((q) => q.recordId.equals(ticketId)))
        .get();
    expect(queueRows, hasLength(1));
    expect(queueRows.first.operation, 'checkin');
    expect(queueRows.first.syncStatus, 'pending');
  });

  test('reconcileOrphanPendingTickets enqueues standard check-in', () async {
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
            status: 'active',
            syncStatus: 'pending',
            createdAt: now,
            vrNo: const Value('VR123'),
            signaturePng: const Value('/tmp/sig.png'),
            slotId: const Value('slot-uuid-1'),
          ),
        );

    expect(await ticketService.countOrphanPendingTickets(), 1);

    final enqueued = await ticketService.reconcileOrphanPendingTickets();
    expect(enqueued, 1);
    expect(await ticketService.countOrphanPendingTickets(), 0);

    final queueRows = await (db.select(db.syncQueue)
          ..where((q) => q.recordId.equals(ticketId)))
        .get();
    expect(queueRows, hasLength(1));
    expect(queueRows.first.operation, 'checkin');
    expect(queueRows.first.syncStatus, 'pending');
  });

  test('linking server ticket while check-in queue pending leaves orphan', () async {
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
            plateNumber: 'NBS2231',
            vehicleBrand: 'Mazda 3',
            vehicleColor: 'Black',
            vehicleType: 'van',
            cellphoneNumber: '09358399761',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: now,
            status: 'active',
            syncStatus: 'pending',
            createdAt: now,
            vrNo: const Value('ZSD'),
          ),
        );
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

    await ticketService.updateServerTicketId(ticketId, '472e7167-36af-4568-8a47-3868a8442541');
    await (db.update(db.syncQueue)..where((q) => q.id.equals('q-checkin'))).write(
          const SyncQueueCompanion(syncStatus: Value('synced')),
        );

    final ticket = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(ticket.syncStatus, 'pending');
    expect(await ticketService.countOrphanPendingTickets(), 1);
    expect(await syncCubit.pendingCount(), 1);
  });

  test('linking server ticket after check-in queue cleared marks synced', () async {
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
            plateNumber: 'NBS2231',
            vehicleBrand: 'Mazda 3',
            vehicleColor: 'Black',
            vehicleType: 'van',
            cellphoneNumber: '09358399761',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: now,
            status: 'active',
            syncStatus: 'pending',
            createdAt: now,
            vrNo: const Value('ZSD'),
          ),
        );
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

    await (db.update(db.syncQueue)..where((q) => q.id.equals('q-checkin'))).write(
          const SyncQueueCompanion(syncStatus: Value('synced')),
        );
    await ticketService.updateServerTicketId(ticketId, '472e7167-36af-4568-8a47-3868a8442541');

    final ticket = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(ticket.syncStatus, 'synced');
    expect(await ticketService.countOrphanPendingTickets(), 0);
    expect(await syncCubit.pendingCount(), 0);
  });

  test('voidExpressTicket removes unsynced express ticket', () async {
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
            plateNumber: 'DNV3170',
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
            syncStatus: 'pending',
            createdAt: now,
            isExpressCashier: const Value(true),
            vrNo: const Value('EP432624'),
          ),
        );
    await db.into(db.syncQueue).insert(
          SyncQueueCompanion.insert(
            id: 'q-express',
            operation: 'checkin',
            queueTableName: 'tickets',
            recordId: ticketId,
            payload: '{}',
            syncStatus: 'pending',
            createdAt: now,
          ),
        );

    final result = await ticketService.voidExpressTicket(localTicketId: ticketId);
    expect(result, ExpressVoidResult.queuedForSync);

    final ticket = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(ticket.status, 'void');
    final voidRows = (await (db.select(db.syncQueue)
              ..where((q) => q.recordId.equals(ticketId)))
            .get())
        .where((q) => q.operation == 'void')
        .toList();
    expect(voidRows, hasLength(1));
    expect(voidRows.first.syncStatus, 'pending');
    final expressRows = await ticketService.expressTicketsForShift(shiftId);
    expect(expressRows, hasLength(1));
    expect(expressRows.single.status, 'void');
  });

  test('enqueueTicketVoid stores pending void sync row', () async {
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
            plateNumber: 'DNV3170',
            vehicleBrand: '',
            vehicleColor: '',
            vehicleType: '',
            cellphoneNumber: '',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: now,
            checkOutAt: Value(now),
            fee: const Value(120.0),
            status: 'void',
            syncStatus: 'synced',
            createdAt: now,
            isExpressCashier: const Value(true),
            vrNo: const Value('EP432624'),
            serverTicketId: const Value('server-uuid-1'),
          ),
        );

    await ticketService.enqueueTicketVoid(
      localTicketId: ticketId,
      serverTicketId: 'server-uuid-1',
      reason: 'Wrong amount',
    );

    final queueRows = await (db.select(db.syncQueue)
          ..where((q) => q.recordId.equals(ticketId)))
        .get();
    expect(queueRows, hasLength(1));
    expect(queueRows.first.operation, 'void');
    expect(queueRows.first.syncStatus, 'pending');
  });

  test('flush clears active server-backed orphan when queue is empty', () async {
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
            plateNumber: 'NBS2231',
            vehicleBrand: 'Mazda 3',
            vehicleColor: 'Black',
            vehicleType: 'van',
            cellphoneNumber: '09358399761',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: now,
            status: 'active',
            syncStatus: 'pending',
            createdAt: now,
            vrNo: const Value('ZSD'),
            serverTicketId: const Value('472e7167-36af-4568-8a47-3868a8442541'),
          ),
        );
    await db.into(db.syncQueue).insert(
          SyncQueueCompanion.insert(
            id: 'q-checkin',
            operation: 'checkin',
            queueTableName: 'tickets',
            recordId: ticketId,
            payload: '{}',
            syncStatus: 'synced',
            createdAt: now,
          ),
        );

    expect(await syncCubit.pendingCount(), 1);

    await syncCubit.flush();

    final ticket = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(ticket.syncStatus, 'synced');
    expect(await syncCubit.pendingCount(), 0);
  });

  test('flush keeps pending void queue for server-backed void ticket', () async {
    const serverId = 'server-uuid-void-pending';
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
            plateNumber: 'ABC1234',
            vehicleBrand: 'Toyota',
            vehicleColor: 'White',
            vehicleType: 'sedan',
            cellphoneNumber: '09171234567',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: now,
            status: 'void',
            syncStatus: 'pending',
            createdAt: now,
            serverTicketId: const Value(serverId),
            voidReason: const Value('Wrong vehicle'),
          ),
        );
    await db.into(db.syncQueue).insert(
          SyncQueueCompanion.insert(
            id: 'q-void-pending',
            operation: 'void',
            queueTableName: 'tickets',
            recordId: ticketId,
            payload:
                '{"local_ticket_id":"$ticketId","server_ticket_id":"$serverId"}',
            syncStatus: 'pending',
            createdAt: now,
          ),
        );

    await ticketService.reconcilePendingServerBackedTickets('fake-token');

    final ticket = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(ticket.status, 'void');
    expect(ticket.syncStatus, 'pending');

    final voidRow = await (db.select(db.syncQueue)
          ..where((q) => q.id.equals('q-void-pending')))
        .getSingle();
    expect(voidRow.syncStatus, 'pending');
  });


  test('reconcileActiveServerBackedOrphans clears express completed with server id', () async {
    const shiftId = 'shift-express-orphan';
    const ticketId = 'TKT-EXPRESS-ORPHAN';
    const serverId = '11111111-1111-4111-8111-111111111111';
    const now = '2026-08-05T03:00:00.000Z';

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
            isExpressCashier: const Value(true),
          ),
        );
    await db.into(db.tickets).insert(
          TicketsCompanion.insert(
            id: ticketId,
            shiftId: shiftId,
            userId: 'user-1',
            branchId: 'branch-1',
            plateNumber: 'ABC456',
            vehicleBrand: '',
            vehicleColor: '',
            vehicleType: '',
            cellphoneNumber: '',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: now,
            checkOutAt: const Value(now),
            fee: const Value(150),
            status: 'completed',
            syncStatus: 'pending',
            createdAt: now,
            serverTicketId: const Value(serverId),
            vrNo: const Value('12345'),
            isExpressCashier: const Value(true),
          ),
        );

    final cleared =
        await ticketService.reconcileActiveServerBackedOrphans();
    expect(cleared, 1);

    final ticket = await (db.select(db.tickets)
          ..where((t) => t.id.equals(ticketId)))
        .getSingle();
    expect(ticket.syncStatus, 'synced');
  });

  group('flushBlockerFor', () {
    test('reports offline', () {
      expect(
        SyncCubit.flushBlockerFor(
          offline: true,
          hasToken: true,
          checkInsBlockedByUnsyncedShift: false,
        ),
        'No internet connection.',
      );
    });

    test('reports missing token', () {
      expect(
        SyncCubit.flushBlockerFor(
          offline: false,
          hasToken: false,
          checkInsBlockedByUnsyncedShift: false,
        ),
        'Sign in online to sync pending transactions.',
      );
    });

    test('reports unsynced open cash before check-ins', () {
      expect(
        SyncCubit.flushBlockerFor(
          offline: false,
          hasToken: true,
          checkInsBlockedByUnsyncedShift: true,
        ),
        'Open cash not synced to server yet.',
      );
    });

    test('returns null when upload can proceed', () {
      expect(
        SyncCubit.flushBlockerFor(
          offline: false,
          hasToken: true,
          checkInsBlockedByUnsyncedShift: false,
        ),
        isNull,
      );
    });
  });
}
