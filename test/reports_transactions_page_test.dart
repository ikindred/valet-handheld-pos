import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/features/reports/domain/reports_format.dart';
import 'package:valet_handheld_pos/features/reports/domain/reports_transactions_page.dart';

void main() {
  test('ReportsTransactionsPage.fromJson parses paginated payload', () {
    final page = ReportsTransactionsPage.fromJson({
      'total': 42,
      'page': 1,
      'limit': 20,
      'totalPages': 3,
      'data': [
        {
          'id': '3fa85f64-5717-4562-b3fc-2c963f66afa6',
          'ticket_number': 'TKT-0123',
          'vr_no': 'VR-2026-00142',
          'plate_number': 'ABC1234',
          'vehicle': 'Toyota Vios',
          'color': 'White',
          'time_in': '08:00',
          'duration_minutes': 150,
          'duration_display': '1h 20m',
          'slot': 'A-12',
          'status': 'active',
          'amount': 150,
        },
      ],
    });

    expect(page.total, 42);
    expect(page.page, 1);
    expect(page.totalPages, 3);
    expect(page.rows, hasLength(1));
    final row = page.rows.first;
    expect(row.ticketId, 'TKT-0123');
    expect(row.serverTransactionId, '3fa85f64-5717-4562-b3fc-2c963f66afa6');
    expect(row.plate, 'ABC1234');
    expect(row.vrNo, 'VR-2026-00142');
    expect(row.vehicle, 'Toyota Vios · White');
    expect(row.timeInDisplay, '08:00');
    expect(row.timeInLabel, '08:00');
    expect(row.timeOutLabel, '—');
    expect(row.durationDisplay, '1h 20m');
    expect(row.status, ReportsTicketRowStatus.parked);
    expect(row.detailId, '3fa85f64-5717-4562-b3fc-2c963f66afa6');
  });

  test(
    'ReportsTicketRowMapper converts UTC ISO time_in/time_out to Manila HH:mm',
    () {
      final page = ReportsTransactionsPage.fromJson({
        'total': 1,
        'page': 1,
        'limit': 20,
        'totalPages': 1,
        'data': [
          {
            'id': '3fa85f64-5717-4562-b3fc-2c963f66afa6',
            'ticket_number': 'TKT-0123',
            'plate_number': 'ABC1234',
            'vehicle': 'Toyota Vios',
            'time_in': '2026-05-08T01:00:00.000Z',
            'time_out': '2026-05-08T03:15:00.000Z',
            'status': 'completed',
          },
        ],
      });

      final row = page.rows.single;
      expect(row.timeInLabel, '09:00');
      expect(row.timeOutLabel, '11:15');
    },
  );

  test('single-day request anchors clock-only rows to that calendar day', () {
    final page = ReportsTransactionsPage.fromJson({
      'total': 1,
      'page': 1,
      'limit': 20,
      'totalPages': 1,
      'data': [
        {
          'id': 'clock-row',
          'ticket_number': 'TKT-CLOCK',
          'time_in': '08:00',
          'status': 'active',
        },
      ],
    }, clockDateAnchor: DateTime(2026, 9, 16));

    final row = page.rows.single;
    expect(row.timeIn, DateTime(2026, 9, 16, 8));
    expect(row.timeInDisplay, contains('2026-09-16'));
  });

  test('Unix millisecond start_date anchors a clock-only check-in', () {
    final startDate = DateTime.utc(2026, 9, 15, 16).millisecondsSinceEpoch;
    final page = ReportsTransactionsPage.fromJson({
      'data': [
        {
          'id': 'unix-row',
          'ticket_number': 'TKT-UNIX',
          'start_date': startDate,
          'time_in': '23:00',
          'status': 'active',
        },
      ],
    });

    expect(page.rows.single.timeIn, DateTime(2026, 9, 16, 23));
  });

  test('checkout_timestamp anchors clock-only checkout to the next day', () {
    final checkout =
        DateTime.utc(2026, 9, 16, 16).millisecondsSinceEpoch ~/ 1000;
    final page = ReportsTransactionsPage.fromJson({
      'data': [
        {
          'id': 'overnight-row',
          'ticket_number': 'TKT-OVERNIGHT',
          'start_date': '2026-09-16',
          'time_in': '23:00',
          'checkout_timestamp': checkout,
          'time_out': '01:00',
          'status': 'completed',
        },
      ],
    });

    final row = page.rows.single;
    expect(row.timeIn, DateTime(2026, 9, 16, 23));
    expect(row.timeOut, DateTime(2026, 9, 17, 1));
  });
}
