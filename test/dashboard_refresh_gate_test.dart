import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/features/dashboard/state/dashboard_cubit.dart';

void main() {
  test('concurrent refresh requests share one active operation', () async {
    final gate = DashboardRefreshGate();
    final release = Completer<void>();
    var runs = 0;

    Future<void> refresh() => gate.run(() async {
      runs++;
      await release.future;
    });

    final first = refresh();
    final second = refresh();

    expect(runs, 1);
    release.complete();
    await Future.wait([first, second]);

    await refresh();
    expect(runs, 2);
  });
}
