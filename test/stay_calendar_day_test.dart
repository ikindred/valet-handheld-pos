import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/core/time/stay_calendar_day.dart';

void main() {
  final day1 = DateTime(2026, 9, 16, 12);
  final day2 = DateTime(2026, 9, 17, 8);
  final day3 = DateTime(2026, 9, 18, 8);

  test('same-day check-in and check-out occupies that day only', () {
    final timeIn = DateTime(2026, 9, 17, 9, 0);
    final timeOut = DateTime(2026, 9, 17, 18, 30);
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: timeOut, day: day2),
      isTrue,
    );
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: timeOut, day: day1),
      isFalse,
    );
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: timeOut, day: day3),
      isFalse,
    );
  });

  test('overnight check-in day1 check-out day2 occupies both days', () {
    final timeIn = DateTime(2026, 9, 16, 22, 15);
    final timeOut = DateTime(2026, 9, 17, 6, 40);
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: timeOut, day: day1),
      isTrue,
    );
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: timeOut, day: day2),
      isTrue,
    );
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: timeOut, day: day3),
      isFalse,
    );
  });

  test('still-parked overnight from day1 occupies day2', () {
    final timeIn = DateTime(2026, 9, 16, 21, 0);
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: null, day: day2),
      isTrue,
    );
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: null, day: day1),
      isTrue,
    );
  });

  test('completed yesterday does not occupy today', () {
    final timeIn = DateTime(2026, 9, 16, 10, 0);
    final timeOut = DateTime(2026, 9, 16, 19, 0);
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: timeOut, day: day2),
      isFalse,
    );
  });

  test('overnight checkout at midnight occupies day 2', () {
    final timeIn = DateTime(2026, 9, 16, 22, 0);
    final timeOut = DateTime(2026, 9, 17);
    expect(
      StayCalendarDay.occupiesDay(timeIn: timeIn, timeOut: timeOut, day: day2),
      isTrue,
    );
  });

  test('overlapsRange includes overnight checkout on day 2 window', () {
    final timeIn = DateTime(2026, 9, 16, 22);
    final timeOut = DateTime(2026, 9, 17, 6);
    expect(
      StayCalendarDay.overlapsRange(
        timeIn: timeIn,
        timeOut: timeOut,
        rangeStart: DateTime(2026, 9, 17),
        rangeEnd: DateTime(2026, 9, 18),
      ),
      isTrue,
    );
    expect(
      StayCalendarDay.overlapsRange(
        timeIn: timeIn,
        timeOut: timeOut,
        rangeStart: DateTime(2026, 9, 18),
        rangeEnd: DateTime(2026, 9, 19),
      ),
      isFalse,
    );
  });
}
