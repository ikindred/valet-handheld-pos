import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/core/sync/local_sync_notifier.dart';
import 'package:valet_handheld_pos/core/time/philippine_time.dart';
import 'package:valet_handheld_pos/data/local/db/app_database.dart';
import 'package:valet_handheld_pos/data/remote/dashboard_api.dart';
import 'package:valet_handheld_pos/data/remote/transactions_api.dart';
import 'package:valet_handheld_pos/data/services/parking_layout_service.dart';
import 'package:valet_handheld_pos/data/services/rate_fetch_service.dart';
import 'package:valet_handheld_pos/data/services/rate_service.dart';
import 'package:valet_handheld_pos/data/services/ticket_service.dart';

void main() {
  test(
    'server transaction cache does not announce a local queue change',
    () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final dio = Dio();
      final notifier = LocalSyncNotifier();
      addTearDown(notifier.dispose);
      final parkingLayout = ParkingLayoutService(db);
      final tickets = TicketService(
        db,
        dio,
        TransactionsApi(dio),
        DashboardApi(dio),
        RateService(db),
        RateFetchService(db, dio, parkingLayout),
        parkingLayout,
        localSyncNotifier: notifier,
      );
      final now = PhilippineTime.now().toIso8601String();
      await db
          .into(db.tickets)
          .insert(
            TicketsCompanion.insert(
              id: 'TKT-CACHED-1',
              shiftId: 'shift-1',
              userId: 'user-1',
              branchId: 'branch-1',
              plateNumber: 'ABC1234',
              vehicleBrand: 'Toyota',
              vehicleColor: 'White',
              vehicleType: 'sedan',
              cellphoneNumber: '',
              damageMarkers: '[]',
              personalBelongings: '[]',
              checkInAt: now,
              status: 'active',
              syncStatus: 'synced',
              createdAt: now,
              serverTicketId: const Value('server-cached-1'),
            ),
          );

      var notifications = 0;
      notifier.addListener(() => notifications++);

      final cached = await tickets.cacheTransactionsFromServerJsonList(
        shiftId: 'shift-1',
        trustServerDateScope: true,
        rows: [
          {
            'id': 'server-cached-1',
            'ticket_number': 'TKT-CACHED-1',
            'status': 'active',
            'time_in': now,
            'vehicle': {'plate_number': 'ABC1234', 'brand': 'Toyota'},
          },
        ],
      );

      expect(cached, 1);
      expect(notifications, 0);
    },
  );
}
