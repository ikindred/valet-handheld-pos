import 'package:flutter/material.dart' show DateTimeRange;

import '../../../core/time/stay_calendar_day.dart';
import '../../check_out/domain/checkout_pricing.dart';
import 'reports_format.dart';
import 'reports_models.dart';

/// Client-side table filters for Reports and Dashboard transaction lists.
///
/// Applied after online merge and on local Drift rows so search / status /
/// date work the same whether the API honored query params or not.
abstract final class ReportsTableFilters {
  static List<ReportsTicketRow> apply({
    required List<ReportsTicketRow> rows,
    required String search,
    required String statusFilter,
    DateTimeRange? dateRange,
    int flatBlockHours = CheckoutPricing.defaultFlatBlockHours,
  }) {
    return [
      for (final row in rows)
        if (matches(
          row: row,
          search: search,
          statusFilter: statusFilter,
          dateRange: dateRange,
          flatBlockHours: flatBlockHours,
        ))
          row,
    ];
  }

  static bool matches({
    required ReportsTicketRow row,
    required String search,
    required String statusFilter,
    DateTimeRange? dateRange,
    int flatBlockHours = CheckoutPricing.defaultFlatBlockHours,
  }) {
    return matchesSearch(row, search) &&
        matchesStatus(row, statusFilter, flatBlockHours: flatBlockHours) &&
        matchesDate(row, dateRange);
  }

  static bool matchesSearch(ReportsTicketRow row, String search) {
    final needle = search.trim().toLowerCase();
    if (needle.isEmpty) return true;
    bool hit(String raw) => raw.trim().toLowerCase().contains(needle);
    return hit(row.ticketId) ||
        hit(row.plate) ||
        hit(row.vrNo) ||
        hit(row.vehicle) ||
        hit(row.slot);
  }

  static bool matchesStatus(
    ReportsTicketRow row,
    String filter, {
    int flatBlockHours = CheckoutPricing.defaultFlatBlockHours,
  }) {
    return switch (filter) {
      'Parked' =>
        row.status != ReportsTicketRowStatus.checkedOut &&
            !isLongStay(row, flatBlockHours: flatBlockHours),
      'Long Stay' =>
        row.status != ReportsTicketRowStatus.checkedOut &&
            isLongStay(row, flatBlockHours: flatBlockHours),
      'Checked Out' => row.status == ReportsTicketRowStatus.checkedOut,
      _ => true,
    };
  }

  static bool isLongStay(
    ReportsTicketRow row, {
    int flatBlockHours = CheckoutPricing.defaultFlatBlockHours,
  }) {
    if (row.status == ReportsTicketRowStatus.checkedOut) return false;
    if (row.status == ReportsTicketRowStatus.longStay) return true;
    final limit = Duration(hours: flatBlockHours);
    return row.duration > limit;
  }

  /// Date filter uses stay occupancy so overnight in day 1 / out day 2
  /// matches a "today" (day 2) range.
  static bool matchesDate(ReportsTicketRow row, DateTimeRange? range) {
    if (range == null) return true;
    // A clock without a calendar date cannot prove that the stay overlaps the
    // requested range. Exclude it instead of leaking another day's row when
    // the backend ignores or only partially applies its date filters.
    if (_isClockOnly(row.timeInDisplay)) return false;
    final timeOut = row.status == ReportsTicketRowStatus.checkedOut
        ? row.timeOut
        : null;
    return StayCalendarDay.overlapsRange(
      timeIn: row.timeIn,
      timeOut: timeOut,
      rangeStart: range.start,
      rangeEnd: range.end,
    );
  }

  static bool _isClockOnly(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return false;
    if (s.contains('T') || RegExp(r'\d{4}-\d{2}-\d{2}').hasMatch(s)) {
      return false;
    }
    return true;
  }
}
