import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/core/api/transaction_payment_summary.dart';
import 'package:valet_handheld_pos/features/cash/models/close_cash_shift_stats.dart';
import 'package:valet_handheld_pos/features/check_in/domain/vehicle_body_type.dart';

void main() {
  test('vehicleTypeLabel maps rate keys to display labels', () {
    expect(CloseCashShiftStats.vehicleTypeLabel('sedan'), 'Sedan/Crossover');
    expect(CloseCashShiftStats.vehicleTypeLabel('ev_phev'), 'EV/PHEV');
    expect(CloseCashShiftStats.vehicleTypeLabel(''), 'Unspecified');
  });

  test('fromAggregates lists every vehicle type with counts', () {
    final stats = CloseCashShiftStats.fromAggregates(
      checkInCount: 5,
      checkoutCount: 4,
      vehiclesIn: 0,
      totalSales: 1200,
      openingFloat: 500,
      byVehicleType: {
        'sedan': 2,
        'suv': 4,
      },
    );
    expect(stats.checkoutCount, 4);
    expect(stats.vehicleTypes.length, VehicleBodyType.values.length);
    expect(
      stats.vehicleTypes.firstWhere((e) => e.label == 'SUV').count,
      4,
    );
    expect(
      stats.vehicleTypes.firstWhere((e) => e.label == 'Van').count,
      0,
    );
  });

  test('fromPayments counts billed succeeding vehicles and hours', () {
    const withinFlat = TransactionPaymentSummary(
      totalDue: 100,
      succeedingTotal: 0,
      durationMinutes: 90,
      flatBlockHours: 3,
    );
    const extraHour = TransactionPaymentSummary(
      totalDue: 160,
      succeedingTotal: 30,
      succeedingRatePerHour: 30,
      durationMinutes: 240,
      flatBlockHours: 3,
    );
    const extraTwoHours = TransactionPaymentSummary(
      totalDue: 190,
      succeedingTotal: 60,
      succeedingRatePerHour: 30,
      durationMinutes: 300,
      flatBlockHours: 3,
    );

    final totals = CloseCashSucceedingTotals.fromPayments([
      withinFlat,
      extraHour,
      extraTwoHours,
      null,
    ]);

    expect(totals.vehicleCount, 2);
    expect(totals.billedHours, 3);
    expect(totals.billedHoursLabel, '3h');
  });

  test('fromPayments ceils partial succeeding hours per vehicle', () {
    const justOverFlat = TransactionPaymentSummary(
      totalDue: 130,
      succeedingTotal: 30,
      succeedingRatePerHour: 30,
      durationMinutes: 181,
      flatBlockHours: 3,
    );
    const justOverTwoHours = TransactionPaymentSummary(
      totalDue: 190,
      succeedingTotal: 60,
      succeedingRatePerHour: 30,
      durationMinutes: 241,
      flatBlockHours: 3,
    );

    final totals = CloseCashSucceedingTotals.fromPayments([
      justOverFlat,
      justOverTwoHours,
    ]);

    expect(totals.vehicleCount, 2);
    expect(totals.billedHours, 3);
  });
}
