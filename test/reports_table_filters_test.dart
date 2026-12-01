import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/features/reports/domain/reports_format.dart';
import 'package:valet_handheld_pos/features/reports/domain/reports_models.dart';
import 'package:valet_handheld_pos/features/reports/domain/reports_table_filters.dart';

void main() {
  ReportsTicketRow row({
    String ticket = 'TKT-1',
    String plate = 'ABC123',
    String vrNo = 'VR-9',
    String vehicle = 'Toyota Vios · White',
    String slot = 'B-04',
    DateTime? timeIn,
    DateTime? timeOut,
    Duration duration = const Duration(hours: 1),
    ReportsTicketRowStatus status = ReportsTicketRowStatus.parked,
    String? timeInDisplay,
  }) {
    return ReportsTicketRow(
      ticketId: ticket,
      plate: plate,
      vrNo: vrNo,
      vehicle: vehicle,
      timeIn: timeIn ?? DateTime(2026, 9, 17, 9),
      timeOut: timeOut,
      duration: duration,
      slot: slot,
      status: status,
      timeInDisplay: timeInDisplay,
    );
  }

  test('search matches ticket, plate, VR, vehicle, and slot', () {
    final r = row();
    expect(ReportsTableFilters.matchesSearch(r, 'tkt-1'), isTrue);
    expect(ReportsTableFilters.matchesSearch(r, 'abc'), isTrue);
    expect(ReportsTableFilters.matchesSearch(r, 'vr-9'), isTrue);
    expect(ReportsTableFilters.matchesSearch(r, 'vios'), isTrue);
    expect(ReportsTableFilters.matchesSearch(r, 'b-04'), isTrue);
    expect(ReportsTableFilters.matchesSearch(r, 'zzz'), isFalse);
  });

  test('status Parked excludes long stay derived from duration', () {
    final parked = row(duration: const Duration(hours: 1));
    final longStay = row(duration: const Duration(hours: 4));
    final out = row(
      status: ReportsTicketRowStatus.checkedOut,
      timeOut: DateTime(2026, 9, 17, 12),
    );
    expect(ReportsTableFilters.matchesStatus(parked, 'Parked'), isTrue);
    expect(ReportsTableFilters.matchesStatus(longStay, 'Parked'), isFalse);
    expect(ReportsTableFilters.matchesStatus(longStay, 'Long Stay'), isTrue);
    expect(ReportsTableFilters.matchesStatus(out, 'Checked Out'), isTrue);
    expect(ReportsTableFilters.matchesStatus(out, 'Parked'), isFalse);
  });

  test('date range includes overnight checkout on day 2', () {
    final overnight = row(
      timeIn: DateTime(2026, 9, 16, 22),
      timeOut: DateTime(2026, 9, 17, 6),
      status: ReportsTicketRowStatus.checkedOut,
    );
    final today = DateTimeRange(
      start: DateTime(2026, 9, 17),
      end: DateTime(2026, 9, 18),
    );
    final yesterday = DateTimeRange(
      start: DateTime(2026, 9, 16),
      end: DateTime(2026, 9, 17),
    );
    expect(ReportsTableFilters.matchesDate(overnight, today), isTrue);
    expect(ReportsTableFilters.matchesDate(overnight, yesterday), isTrue);
  });

  test('date range hides completed stays from a previous day', () {
    final done = row(
      timeIn: DateTime(2026, 9, 16, 10),
      timeOut: DateTime(2026, 9, 16, 18),
      status: ReportsTicketRowStatus.checkedOut,
    );
    final today = DateTimeRange(
      start: DateTime(2026, 9, 17),
      end: DateTime(2026, 9, 18),
    );
    expect(ReportsTableFilters.matchesDate(done, today), isFalse);
  });

  test('clock-only API time_in is excluded from a dated range', () {
    final apiClock = row(
      timeIn: DateTime(2026, 9, 17, 8),
      timeInDisplay: '08:00',
    );
    final yesterday = DateTimeRange(
      start: DateTime(2026, 9, 16),
      end: DateTime(2026, 9, 17),
    );
    expect(ReportsTableFilters.matchesDate(apiClock, yesterday), isFalse);
  });
}
