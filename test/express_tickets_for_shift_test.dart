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

  const shiftId = 'shift-today';
  const oldShiftId = 'shift-yesterday';
  const userId = 'user-1';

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

  Future<void> seedShift(String id) async {
    await db.into(db.shifts).insert(
          ShiftsCompanion.insert(
            id: id,
            userId: userId,
            branchId: 'branch-1',
            openedAt: '2026-07-27T18:00:00.000',
            openingFloat: 100,
            status: 'open',
            syncStatus: 'synced',
            createdAt: '2026-07-27T18:00:00.000',
          ),
        );
  }

  Future<void> insertExpress({
    required String id,
    required String shiftId,
    required String checkInAt,
    required String syncStatus,
  }) async {
    await db.into(db.tickets).insert(
          TicketsCompanion.insert(
            id: id,
            shiftId: shiftId,
            userId: userId,
            branchId: 'branch-1',
            plateNumber: 'ABC123',
            vehicleBrand: '',
            vehicleColor: '',
            vehicleType: '',
            cellphoneNumber: '',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: checkInAt,
            checkOutAt: Value(checkInAt),
            fee: const Value(120),
            status: 'completed',
            syncStatus: syncStatus,
            createdAt: checkInAt,
            isExpressCashier: const Value(true),
            vrNo: Value('VR-$id'),
          ),
        );
  }

  test('includes today synced and older pending on same shift', () async {
    await seedShift(shiftId);
    final ph = PhilippineTime.now();
    final today = PhilippineTime.formatIso(
      DateTime(ph.year, ph.month, ph.day, 9),
    );
    final yesterday = PhilippineTime.formatIso(
      DateTime(ph.year, ph.month, ph.day, 22).subtract(const Duration(days: 1)),
    );

    await insertExpress(
      id: 'TKT-TODAY',
      shiftId: shiftId,
      checkInAt: today,
      syncStatus: 'synced',
    );
    await insertExpress(
      id: 'TKT-YDAY-PENDING',
      shiftId: shiftId,
      checkInAt: yesterday,
      syncStatus: 'pending',
    );
    await insertExpress(
      id: 'TKT-YDAY-SYNCED',
      shiftId: shiftId,
      checkInAt: yesterday,
      syncStatus: 'synced',
    );

    final rows = await tickets.expressTicketsForShift(shiftId, userId: userId);
    final ids = rows.map((t) => t.id).toSet();

    expect(ids, containsAll(['TKT-TODAY', 'TKT-YDAY-PENDING']));
    expect(ids, isNot(contains('TKT-YDAY-SYNCED')));
  });

  test('includes unsynced express from a prior shift for same user', () async {
    await seedShift(oldShiftId);
    await seedShift(shiftId);
    final ph = PhilippineTime.now();
    final yesterday = PhilippineTime.formatIso(
      DateTime(ph.year, ph.month, ph.day, 23).subtract(const Duration(days: 1)),
    );

    await insertExpress(
      id: 'TKT-OLD-SHIFT-PENDING',
      shiftId: oldShiftId,
      checkInAt: yesterday,
      syncStatus: 'pending',
    );

    final rows = await tickets.expressTicketsForShift(shiftId, userId: userId);
    expect(rows.map((t) => t.id), contains('TKT-OLD-SHIFT-PENDING'));
  });

  test('hides older synced express that is not today', () async {
    await seedShift(shiftId);
    final ph = PhilippineTime.now();
    final yesterday = PhilippineTime.formatIso(
      DateTime(ph.year, ph.month, ph.day, 20).subtract(const Duration(days: 1)),
    );

    await insertExpress(
      id: 'TKT-OLD-SYNCED',
      shiftId: shiftId,
      checkInAt: yesterday,
      syncStatus: 'synced',
    );

    final rows = await tickets.expressTicketsForShift(shiftId, userId: userId);
    expect(rows, isEmpty);
  });
}
