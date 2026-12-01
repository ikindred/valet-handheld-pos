import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/core/time/philippine_time.dart';
import 'package:valet_handheld_pos/data/local/db/app_database.dart';
import 'package:valet_handheld_pos/data/remote/dashboard_api.dart';
import 'package:valet_handheld_pos/data/remote/transactions_api.dart';
import 'package:valet_handheld_pos/data/services/parking_layout_service.dart';
import 'package:valet_handheld_pos/data/services/rate_fetch_service.dart';
import 'package:valet_handheld_pos/data/services/rate_service.dart';
import 'package:valet_handheld_pos/data/services/ticket_service.dart';

void main() {
  late AppDatabase db;
  late TicketService tickets;

  const shiftId = 'shift-void-1';
  const ticketId = 'TKT-VOID-1';
  const serverId = 'server-uuid-void-1';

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
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedActiveSessionAndShift(String id) async {
    final now = PhilippineTime.iso8601Now();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final accountId = await db.into(db.offlineAccounts).insert(
          OfflineAccountsCompanion.insert(
            serverUserId: 'user-1',
            email: 'cashier@test.com',
            passwordHash: 'hash',
            fullName: 'Cashier',
            role: 'cashier',
            lastOnlineLogin: ts,
            createdAt: ts,
            updatedAt: ts,
          ),
        );
    await db.into(db.sessions).insert(
          SessionsCompanion.insert(
            userId: accountId,
            loginAt: ts,
            authToken: const Value('token'),
            isActive: const Value(true),
          ),
        );
    await db.into(db.shifts).insert(
          ShiftsCompanion.insert(
            id: id,
            userId: 'user-1',
            branchId: 'branch-1',
            openedAt: now,
            openingFloat: 100,
            status: 'open',
            syncStatus: 'synced',
            createdAt: now,
          ),
        );
  }

  Future<void> seedSyncedCheckIn() async {
    final now = PhilippineTime.now().toIso8601String();
    await db
        .into(db.shifts)
        .insert(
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
    await db
        .into(db.tickets)
        .insert(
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
            status: 'active',
            syncStatus: 'synced',
            createdAt: now,
            serverTicketId: const Value(serverId),
            parkingInfo: const Value('{"slot":"L01"}'),
          ),
        );
  }

  test(
    'online check-in then offline void: stale checked-in server row is link-only',
    () async {
      await seedSyncedCheckIn();
      final now = PhilippineTime.now().toIso8601String();

      await (db.update(db.tickets)..where((t) => t.id.equals(ticketId))).write(
        const TicketsCompanion(
          status: Value('void'),
          syncStatus: Value('pending'),
          voidReason: Value('Wrong car'),
        ),
      );
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              id: 'q-offline-void',
              operation: 'void',
              queueTableName: 'tickets',
              recordId: ticketId,
              payload:
                  '{"local_ticket_id":"$ticketId","server_ticket_id":"$serverId","reason":"Wrong car"}',
              syncStatus: 'pending',
              createdAt: now,
            ),
          );

      await tickets.cacheTransactionsFromServerJsonList(
        shiftId: shiftId,
        rows: [
          {
            'id': serverId,
            'ticket_number': ticketId,
            'status': 'active',
            'time_in': now,
            'plate_number': 'ZZZ9999',
            'vehicle': {'plate_number': 'ZZZ9999', 'brand': 'Honda'},
            'parking': {'slot': 'L99'},
          },
        ],
      );

      final row = await tickets.ticketById(ticketId);
      expect(row, isNotNull);
      expect(row!.status, 'void');
      expect(row.plateNumber, 'ABC1234');
      expect(row.voidReason, 'Wrong car');
      expect(row.syncStatus, 'pending');
      expect(row.parkingInfo, contains('L01'));

      final voidQueue = await (db.select(
        db.syncQueue,
      )..where((q) => q.recordId.equals(ticketId))).get();
      expect(voidQueue.any((q) => q.operation == 'void'), isTrue);
    },
  );

  test('cacheTransactionsFromServerJsonList preserves offline void', () async {
    final now = PhilippineTime.now().toIso8601String();

    await db
        .into(db.shifts)
        .insert(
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

    await db
        .into(db.tickets)
        .insert(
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
            voidReason: const Value('Wrong plate'),
          ),
        );

    await db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            id: 'q-void-1',
            operation: 'void',
            queueTableName: 'tickets',
            recordId: ticketId,
            payload:
                '{"local_ticket_id":"$ticketId","server_ticket_id":"$serverId"}',
            syncStatus: 'pending',
            createdAt: now,
          ),
        );

    await tickets.cacheTransactionsFromServerJsonList(
      shiftId: shiftId,
      rows: [
        {
          'id': serverId,
          'ticket_number': ticketId,
          'status': 'active',
          'time_in': now,
          'vehicle': {'plate_number': 'ABC1234', 'brand': 'Toyota'},
        },
      ],
    );

    final row = await tickets.ticketById(ticketId);
    expect(row, isNotNull);
    expect(row!.status, 'void');
    expect(row.voidReason, 'Wrong plate');
    expect(row.syncStatus, 'pending');
  });

  test('partial completed server row preserves local checkout time', () async {
    const checkIn = '2026-09-22T06:30:00.000';
    const checkOut = '2026-09-22T07:24:00.000';
    await db
        .into(db.tickets)
        .insert(
          TicketsCompanion.insert(
            id: ticketId,
            shiftId: shiftId,
            userId: 'user-1',
            branchId: 'branch-1',
            plateNumber: 'IVR0662',
            vehicleBrand: 'Kia Sportage',
            vehicleColor: 'Blue',
            vehicleType: 'suv',
            cellphoneNumber: '',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: checkIn,
            checkOutAt: const Value(checkOut),
            status: 'completed',
            syncStatus: 'synced',
            createdAt: checkIn,
            serverTicketId: const Value(serverId),
          ),
        );

    await tickets.cacheTransactionsFromServerJsonList(
      shiftId: shiftId,
      trustServerDateScope: true,
      rows: [
        {
          'id': serverId,
          'ticket_number': ticketId,
          'status': 'completed',
          'time_in': '2026-09-21T22:30:00.000Z',
          'vehicle': {'plate_number': 'IVR0662', 'brand': 'Kia Sportage'},
        },
      ],
    );

    final row = await tickets.ticketById(ticketId);
    expect(row?.checkOutAt, checkOut);
  });

  test('stale server refresh cannot move checkout time backwards', () async {
    const checkIn = '2026-09-22T06:30:00.000';
    const updatedCheckOut = '2026-09-22T07:24:00.000';
    const staleCheckOut = '2026-09-22T06:30:00.000';
    await db
        .into(db.tickets)
        .insert(
          TicketsCompanion.insert(
            id: ticketId,
            shiftId: shiftId,
            userId: 'user-1',
            branchId: 'branch-1',
            plateNumber: 'IVR0662',
            vehicleBrand: 'Kia Sportage',
            vehicleColor: 'Blue',
            vehicleType: 'suv',
            cellphoneNumber: '',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: checkIn,
            checkOutAt: const Value(staleCheckOut),
            status: 'completed',
            syncStatus: 'synced',
            createdAt: checkIn,
            serverTicketId: const Value(serverId),
          ),
        );

    Future<void> cacheCheckout(String timeOut) =>
        tickets.cacheTransactionsFromServerJsonList(
          shiftId: shiftId,
          trustServerDateScope: true,
          rows: [
            {
              'id': serverId,
              'ticket_number': ticketId,
              'status': 'completed',
              'time_in': checkIn,
              'time_out': timeOut,
              'vehicle': {'plate_number': 'IVR0662'},
            },
          ],
        );

    await cacheCheckout(updatedCheckOut);
    expect((await tickets.ticketById(ticketId))?.checkOutAt, updatedCheckOut);

    await cacheCheckout(staleCheckOut);
    expect((await tickets.ticketById(ticketId))?.checkOutAt, updatedCheckOut);

    await cacheCheckout('2026-09-21T22:30:00.000Z');
    expect((await tickets.ticketById(ticketId))?.checkOutAt, updatedCheckOut);
  });

  test('refresh caches camel-case checkout time into Drift', () async {
    const checkIn = '2026-09-22T06:30:00.000';
    await db
        .into(db.tickets)
        .insert(
          TicketsCompanion.insert(
            id: ticketId,
            shiftId: shiftId,
            userId: 'user-1',
            branchId: 'branch-1',
            plateNumber: 'IVR0662',
            vehicleBrand: 'Kia Sportage',
            vehicleColor: 'Blue',
            vehicleType: 'suv',
            cellphoneNumber: '',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: checkIn,
            status: 'active',
            syncStatus: 'synced',
            createdAt: checkIn,
            serverTicketId: const Value(serverId),
          ),
        );

    await tickets.cacheTransactionsFromServerJsonList(
      shiftId: shiftId,
      trustServerDateScope: true,
      rows: [
        {
          'id': serverId,
          'ticket_number': ticketId,
          'status': 'completed',
          'time_in': checkIn,
          'checkOutAt': '2026-09-21T23:24:00.000Z',
          'vehicle': {'plate_number': 'IVR0662'},
        },
      ],
    );

    final row = await tickets.ticketById(ticketId);
    expect(row?.status, 'completed');
    expect(row?.checkOutAt, '2026-09-21T23:24:00.000Z');
  });

  test('express offline void survives server completed row', () async {
    final now = PhilippineTime.now().toIso8601String();

    await db
        .into(db.shifts)
        .insert(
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

    await db
        .into(db.tickets)
        .insert(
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
            syncStatus: 'pending',
            createdAt: now,
            serverTicketId: const Value(serverId),
            isExpressCashier: const Value(true),
            vrNo: const Value('EP432624'),
            voidReason: const Value('Duplicate sale'),
          ),
        );

    await db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            id: 'q-express-void',
            operation: 'void',
            queueTableName: 'tickets',
            recordId: ticketId,
            payload:
                '{"local_ticket_id":"$ticketId","server_ticket_id":"$serverId"}',
            syncStatus: 'pending',
            createdAt: now,
          ),
        );

    await tickets.cacheTransactionsFromServerJsonList(
      shiftId: shiftId,
      expressOnly: true,
      rows: [
        {
          'id': serverId,
          'ticket_number': ticketId,
          'status': 'completed',
          'time_in': now,
          'time_out': now,
          'is_express_cashier': true,
          'vehicle': {'plate_number': 'DNV3170'},
        },
      ],
    );

    final row = await tickets.ticketById(ticketId);
    expect(row, isNotNull);
    expect(row!.status, 'void');
    expect(row.isExpressCashier, isTrue);
    expect(row.voidReason, 'Duplicate sale');
    expect(row.syncStatus, 'pending');
  });

  test('expressOnly cache skips standard valet rows from API', () async {
    final now = PhilippineTime.now().toIso8601String();
    final ts = DateTime.now().millisecondsSinceEpoch;

    final acctId = await db
        .into(db.offlineAccounts)
        .insert(
          OfflineAccountsCompanion.insert(
            serverUserId: 'user-1',
            email: 'cashier@test.com',
            passwordHash: 'hash',
            fullName: 'Cashier',
            role: 'cashier',
            lastOnlineLogin: ts,
            createdAt: ts,
            updatedAt: ts,
          ),
        );
    await db
        .into(db.sessions)
        .insert(
          SessionsCompanion.insert(
            userId: acctId,
            loginAt: ts,
            authToken: const Value('token'),
            isActive: const Value(true),
          ),
        );

    await db
        .into(db.shifts)
        .insert(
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

    final cached = await tickets.cacheTransactionsFromServerJsonList(
      shiftId: shiftId,
      expressOnly: true,
      trustServerDateScope: true,
      rows: [
        {
          'id': 'std-uuid-1',
          'ticket_number': 'TKT-STD-1',
          'status': 'completed',
          'time_in': now,
          'time_out': now,
          'valet_type': 'standard_valet',
          'vehicle': {'plate_number': 'ABC1234'},
        },
        {
          'id': 'exp-uuid-1',
          'ticket_number': 'TKT-EXP-1',
          'status': 'completed',
          'time_in': now,
          'time_out': now,
          'is_express_cashier': true,
          'vehicle': {'plate_number': 'XYZ9999'},
        },
      ],
    );

    expect(cached, 1);
    expect(await tickets.ticketById('TKT-STD-1'), isNull);
    final express = await tickets.ticketById('TKT-EXP-1');
    expect(express, isNotNull);
    expect(express!.isExpressCashier, isTrue);
  });

  test('checked_out plus checkout_timestamp caches as completed', () async {
    const newShiftId = 'shift-new-completed';
    await seedActiveSessionAndShift(newShiftId);
    final checkout = DateTime.utc(2026, 9, 16, 2, 30)
            .millisecondsSinceEpoch ~/
        1000;

    final cached = await tickets.cacheTransactionsFromServerJsonList(
      shiftId: newShiftId,
      trustServerDateScope: true,
      rows: [
        {
          'id': 'srv-done',
          'ticket_number': 'TKT-DONE',
          'status': 'checked_out',
          'time_in': '2026-09-16T08:00:00+08:00',
          'checkout_timestamp': checkout,
          'vehicle': {'plate_number': 'ABC123'},
        },
      ],
    );

    final row = await tickets.ticketById('TKT-DONE');
    expect(cached, 1);
    expect(row?.status, 'completed');
    expect(row?.checkOutAt, isNotNull);
    expect(
      PhilippineTime.fromApiIso(row!.checkOutAt!),
      PhilippineTime.fromUnixSeconds(checkout),
    );
  });

  test('ticket_lost checked-out server row remains lost', () async {
    const newShiftId = 'shift-new-lost';
    await seedActiveSessionAndShift(newShiftId);
    final checkout = DateTime.utc(2026, 9, 16, 3).millisecondsSinceEpoch ~/ 1000;

    final cached = await tickets.cacheTransactionsFromServerJsonList(
      shiftId: newShiftId,
      trustServerDateScope: true,
      rows: [
        {
          'id': 'srv-lost',
          'ticket_number': 'TKT-LOST',
          'status': 'checked_out',
          'ticket_lost': true,
          'time_in': '2026-09-16T08:00:00+08:00',
          'checkout_timestamp': checkout,
          'vehicle': {'plate_number': 'LOST123'},
        },
      ],
    );

    final row = await tickets.ticketById('TKT-LOST');
    expect(cached, 1);
    expect(row?.status, 'lost');
    expect(row?.ticketLost, isTrue);
    expect(row?.checkOutAt, isNotNull);
  });

  test('close-cashed historical checkout is not attached to new shift', () async {
    const newShiftId = 'shift-new-history';
    await seedActiveSessionAndShift(newShiftId);

    final cached = await tickets.cacheTransactionsFromServerJsonList(
      shiftId: newShiftId,
      trustServerDateScope: true,
      rows: [
        {
          'id': 'srv-old',
          'ticket_number': 'TKT-OLD',
          'status': 'checked_out',
          'included_in_close_cash': true,
          'time_in': '2026-09-15T08:00:00+08:00',
          'checkout_timestamp':
              DateTime.utc(2026, 9, 15, 2).millisecondsSinceEpoch ~/ 1000,
          'vehicle': {'plate_number': 'OLD123'},
        },
      ],
    );

    expect(cached, 0);
    expect(await tickets.ticketById('TKT-OLD'), isNull);
  });

  test('incomplete server row is not invented as an active ticket', () async {
    const newShiftId = 'shift-new-incomplete';
    await seedActiveSessionAndShift(newShiftId);

    final cached = await tickets.cacheTransactionsFromServerJsonList(
      shiftId: newShiftId,
      trustServerDateScope: true,
      rows: [
        {
          'id': 'srv-incomplete',
          'ticket_number': 'TKT-INCOMPLETE',
          'vehicle': {'plate_number': 'UNKNOWN1'},
        },
      ],
    );

    expect(cached, 0);
    expect(await tickets.ticketById('TKT-INCOMPLETE'), isNull);
  });

  test('same-day checkout before new shift is not rehydrated', () async {
    const newShiftId = 'shift-new-same-day';
    await seedActiveSessionAndShift(newShiftId);
    final checkout = PhilippineTime.now().subtract(const Duration(minutes: 30));
    final checkIn = checkout.subtract(const Duration(hours: 1));

    final cached = await tickets.cacheTransactionsFromServerJsonList(
      shiftId: newShiftId,
      trustServerDateScope: true,
      skipClosedHistory: true,
      rows: [
        {
          'id': 'srv-same-day',
          'ticket_number': 'TKT-SAME-DAY',
          'status': 'checked_out',
          'time_in': PhilippineTime.formatIso(checkIn),
          'checkout_timestamp':
              PhilippineTime.wallComponentsToUtc(checkout)
                      .millisecondsSinceEpoch ~/
                  1000,
          'vehicle': {'plate_number': 'SAME123'},
        },
      ],
    );

    expect(cached, 0);
    expect(await tickets.ticketById('TKT-SAME-DAY'), isNull);
  });

  test('same-day lost checkout before new shift is not rehydrated', () async {
    const newShiftId = 'shift-new-same-day-lost';
    await seedActiveSessionAndShift(newShiftId);
    final checkout = PhilippineTime.now().subtract(const Duration(minutes: 20));

    final cached = await tickets.cacheTransactionsFromServerJsonList(
      shiftId: newShiftId,
      trustServerDateScope: true,
      skipClosedHistory: true,
      rows: [
        {
          'id': 'srv-same-day-lost',
          'ticket_number': 'TKT-SAME-DAY-LOST',
          'ticket_lost': true,
          'time_in': PhilippineTime.formatIso(
            checkout.subtract(const Duration(hours: 2)),
          ),
          'checkout_timestamp':
              PhilippineTime.wallComponentsToUtc(checkout)
                      .millisecondsSinceEpoch ~/
                  1000,
          'vehicle': {'plate_number': 'LOST321'},
        },
      ],
    );

    expect(cached, 0);
    expect(await tickets.ticketById('TKT-SAME-DAY-LOST'), isNull);
  });

  test('undated terminal row is not rehydrated into the open shift', () async {
    const newShiftId = 'shift-new-undated-terminal';
    await seedActiveSessionAndShift(newShiftId);

    final cached = await tickets.cacheTransactionsFromServerJsonList(
      shiftId: newShiftId,
      trustServerDateScope: true,
      skipClosedHistory: true,
      rows: [
        {
          'id': 'srv-undated-terminal',
          'ticket_number': 'TKT-UNDATED-TERMINAL',
          'status': 'checked_out',
          'vehicle': {'plate_number': 'NODATE1'},
        },
      ],
    );

    expect(cached, 0);
    expect(await tickets.ticketById('TKT-UNDATED-TERMINAL'), isNull);
  });
}
