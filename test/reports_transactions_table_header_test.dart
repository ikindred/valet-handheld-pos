import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/features/reports/presentation/widgets/reports_widgets.dart';

void main() {
  testWidgets('date and refresh controls align to the card right edge', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: ReportsTransactionsTableCard(
              rowCount: 0,
              rows: [],
              dateLabel: 'Sep 21, 2026',
              onRefresh: _noop,
            ),
          ),
        ),
      ),
    );

    final cardRight = tester
        .getRect(find.byType(ReportsTransactionsTableCard))
        .right;
    final refreshRight = tester.getRect(find.byTooltip('Refresh')).right;

    expect(cardRight - refreshRight, lessThanOrEqualTo(24));
  });

  testWidgets('header does not overflow on a narrow card', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: ReportsTransactionsTableCard(
              rowCount: 100,
              rows: [],
              dateLabel: 'September 21, 2026',
              onRefresh: _noop,
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}

void _noop() {}
