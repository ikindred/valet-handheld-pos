import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/core/time/philippine_time.dart';

void main() {
  test('PhilippineTime.now is UTC+8 wall clock', () {
    final utc = DateTime.now().toUtc();
    final ph = PhilippineTime.now();
    final expected = utc.add(const Duration(hours: 8));
    expect(ph.year, expected.year);
    expect(ph.month, expected.month);
    expect(ph.day, expected.day);
    expect(ph.hour, expected.hour);
    expect(ph.minute, expected.minute);
  });

  test('fromApiClock converts UTC ISO to Manila wall and formats HH:mm', () {
    final ph = PhilippineTime.fromApiClock('2026-05-08T01:00:00.000Z');
    expect(ph.year, 2026);
    expect(ph.month, 5);
    expect(ph.day, 8);
    expect(ph.hour, 9);
    expect(ph.minute, 0);
    expect(PhilippineTime.formatMilitaryHm(ph), '09:00');
  });

  test('fromApiClock treats HH:mm as Manila wall on today', () {
    final ph = PhilippineTime.fromApiClock('17:08');
    expect(ph.hour, 17);
    expect(ph.minute, 8);
    expect(PhilippineTime.formatMilitaryHm(ph), '17:08');
  });

  test('fromApiClock converts 12-hour clock to Manila HH:mm', () {
    expect(PhilippineTime.formatMilitaryHm(PhilippineTime.fromApiClock('8:00 AM')), '08:00');
    expect(PhilippineTime.formatMilitaryHm(PhilippineTime.fromApiClock('1:30 PM')), '13:30');
    expect(PhilippineTime.formatMilitaryHm(PhilippineTime.fromApiClock('12:00 AM')), '00:00');
  });
}
