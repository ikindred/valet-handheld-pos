import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/features/dashboard/domain/dashboard_recent_format.dart';

void main() {
  test('missing checkout time is shown as unavailable, not check-in time', () {
    final label = DashboardRecentFormat.checkedOutSubline(
      DateTime(2026, 9, 22, 6, 30),
      null,
    );

    expect(label, 'In at 06:30 — Out at —');
  });
}
