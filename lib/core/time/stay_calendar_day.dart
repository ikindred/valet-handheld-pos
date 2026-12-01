/// Calendar-day occupancy for a parking stay (Manila wall dates).
abstract final class StayCalendarDay {
  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  /// Whether the stay occupies [day] (year/month/day of [day] are used).
  ///
  /// Still-parked ([timeOut] null) occupies every day from check-in through
  /// [day] inclusive. Completed stays occupy every calendar day from check-in
  /// through check-out inclusive, so overnight in on day 1 / out on day 2 is
  /// visible on both days.
  static bool occupiesDay({
    required DateTime timeIn,
    DateTime? timeOut,
    required DateTime day,
  }) {
    final d = dateOnly(day);
    final inDay = dateOnly(timeIn);
    if (inDay.isAfter(d)) return false;
    if (timeOut == null) return true;
    final outDay = dateOnly(timeOut);
    return !outDay.isBefore(d);
  }

  /// Whether the stay overlaps a half-open `[rangeStart, rangeEnd)` window.
  ///
  /// Overnight in on day 1 / out on day 2 overlaps both the day-1 range and
  /// the day-2 range. Still-parked overlaps every window after check-in.
  static bool overlapsRange({
    required DateTime timeIn,
    DateTime? timeOut,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    if (!timeIn.isBefore(rangeEnd)) return false;
    if (timeOut == null) return true;
    return !timeOut.isBefore(rangeStart);
  }
}
