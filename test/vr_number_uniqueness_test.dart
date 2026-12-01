import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/core/formatting/vr_number.dart';
import 'package:valet_handheld_pos/data/local/db/app_database.dart';
import 'package:valet_handheld_pos/data/remote/check_in_exceptions.dart';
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
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedShift() async {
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
  }

  Future<void> insertTicket({
    required String id,
    required String vrNo,
    String? parkingType,
    String status = 'completed',
  }) async {
    await db.into(db.tickets).insert(
          TicketsCompanion.insert(
            id: id,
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
            status: status,
            syncStatus: 'synced',
            createdAt: now,
            checkOutAt: status == 'completed' ? Value(now) : const Value.absent(),
            vrNo: Value(vrNo),
            parkingType: Value(parkingType),
          ),
        );
  }

  group('normalizeVrNumber', () {
    test('keeps digits only', () {
      expect(normalizeVrNumber(' vr-001 '), '001');
      expect(normalizeVrNumber('EP346890'), '346890');
      expect(normalizeVrNumber('12345'), '12345');
    });
  });

  group('TicketService VR uniqueness', () {
    test('ticketByVrNo finds existing ticket case-insensitively', () async {
      await seedShift();
      await insertTicket(id: 'TKT-1', vrNo: '100');

      final found = await tickets.ticketByVrNo('vr-100');
      expect(found?.id, 'TKT-1');
    });

    test('ticketByVrNo ignores draft tickets', () async {
      await seedShift();
      await insertTicket(id: 'TKT-DRAFT', vrNo: '200', status: 'draft');

      expect(await tickets.ticketByVrNo('200'), isNull);
    });

    test('ticketByVrNo excludes provided ticket id', () async {
      await seedShift();
      await insertTicket(id: 'TKT-1', vrNo: '300');

      expect(
        await tickets.ticketByVrNo('300', excludeTicketId: 'TKT-1'),
        isNull,
      );
    });

    test('ensureVrNoAvailable throws when same VR used', () async {
      await seedShift();
      await insertTicket(id: 'TKT-1', vrNo: '400', parkingType: 'QW');

      expect(
        () => tickets.ensureVrNoAvailable('400'),
        throwsA(isA<VrNumberAlreadyUsedException>()),
      );
    });

    test('same VR with null vs typed parking_type is duplicate', () async {
      await seedShift();
      await insertTicket(id: 'TKT-1', vrNo: '123', parkingType: 'qw');

      expect(
        () => tickets.ensureVrNoAvailable('123'),
        throwsA(isA<VrNumberAlreadyUsedException>()),
      );
      expect(
        (await tickets.ticketByVrNo('123'))?.id,
        'TKT-1',
      );
    });

    test('same VR with different parking_type is duplicate', () async {
      await seedShift();
      await insertTicket(id: 'TKT-1', vrNo: '123', parkingType: 'qw');

      expect(
        () => tickets.ensureVrNoAvailable('123'),
        throwsA(isA<VrNumberAlreadyUsedException>()),
      );
    });

    test('different VR is allowed even with same parking_type', () async {
      await seedShift();
      await insertTicket(id: 'TKT-1', vrNo: '123', parkingType: 'qw');

      await tickets.ensureVrNoAvailable('124');
      expect(await tickets.ticketByVrNo('124'), isNull);
    });

    test('persistExpressCheckInLocally rejects same VR any parking_type', () async {
      await seedShift();
      await insertTicket(id: 'TKT-1', vrNo: '500', parkingType: 'VP');

      expect(
        () => tickets.persistExpressCheckInLocally(
          ticketId: 'TKT-2',
          shiftId: shiftId,
          userId: 'user-1',
          branchId: 'branch-1',
          plateNumber: 'XYZ999',
          amount: 100,
          vrNo: '500',
          parkingType: 'EP',
        ),
        throwsA(isA<VrNumberAlreadyUsedException>()),
      );
    });

    test('persistExpressCheckInLocally allows different VR', () async {
      await seedShift();
      await insertTicket(id: 'TKT-1', vrNo: '123', parkingType: 'qw');

      final row = await tickets.persistExpressCheckInLocally(
        ticketId: 'TKT-2',
        shiftId: shiftId,
        userId: 'user-1',
        branchId: 'branch-1',
        plateNumber: 'XYZ999',
        amount: 100,
        vrNo: '124',
        parkingType: 'qw',
      );
      expect(row.id, 'TKT-2');
      expect(row.vrNo, '124');
    });
  });
}
