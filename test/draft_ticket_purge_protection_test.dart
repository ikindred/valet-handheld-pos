import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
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

  const shiftId = 'shift-1';
  const userId = 'user-1';
  const branchId = 'branch-1';
  const now = '2026-09-07T03:00:00.000Z';

  setUp(() {
    db = AppDatabase.memory();
    final dio = Dio();
    final parkingLayout = ParkingLayoutService(db);
    final rateFetch = RateFetchService(db, dio, parkingLayout);
    tickets = TicketService(
      db,
      dio,
      TransactionsApi(dio),
      DashboardApi(dio),
      RateService(db),
      rateFetch,
      parkingLayout,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedShift() async {
    await db.into(db.shifts).insert(
          ShiftsCompanion.insert(
            id: shiftId,
            userId: userId,
            branchId: branchId,
            openedAt: now,
            openingFloat: 100,
            status: 'open',
            syncStatus: 'synced',
            createdAt: now,
          ),
        );
  }

  test('purgeOrphanedDrafts keeps the active check-in draft', () async {
    await seedShift();
    final active = await tickets.createDraftTicket(
      shiftId: shiftId,
      userId: userId,
      branchId: branchId,
    );
    await db.into(db.tickets).insert(
          TicketsCompanion.insert(
            id: 'TKT-ORPHAN-DRAFT',
            shiftId: shiftId,
            userId: userId,
            branchId: branchId,
            plateNumber: '',
            vehicleBrand: '',
            vehicleColor: '',
            vehicleType: '',
            cellphoneNumber: '',
            damageMarkers: '[]',
            personalBelongings: '[]',
            checkInAt: now,
            status: 'draft',
            syncStatus: 'pending',
            createdAt: now,
          ),
        );

    await tickets.purgeOrphanedDrafts(shiftId);

    expect(await tickets.ticketById(active), isNotNull);
    expect(await tickets.ticketById('TKT-ORPHAN-DRAFT'), isNull);
  });

  test('ensureDraftTicketRow recreates a missing draft with the same id', () async {
    await seedShift();
    const tid = 'TKT-260907-0FD2-113335';
    await tickets.ensureDraftTicketRow(
      ticketId: tid,
      shiftId: shiftId,
      userId: userId,
      branchId: branchId,
    );
    final row = await tickets.ticketById(tid);
    expect(row, isNotNull);
    expect(row!.status, 'draft');

    await db.delete(db.tickets).go();
    expect(await tickets.ticketById(tid), isNull);

    await tickets.ensureDraftTicketRow(
      ticketId: tid,
      shiftId: shiftId,
      userId: userId,
      branchId: branchId,
    );
    expect(await tickets.ticketById(tid), isNotNull);
    await tickets.purgeOrphanedDrafts(shiftId);
    expect(await tickets.ticketById(tid), isNotNull);
  });
}
