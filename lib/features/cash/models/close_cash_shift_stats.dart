import '../../../core/api/transaction_payment_summary.dart';
import '../../check_in/domain/vehicle_body_type.dart';

class CloseCashVehicleTypeStat {
  const CloseCashVehicleTypeStat({
    required this.label,
    required this.count,
  });

  final String label;
  final int count;
}

/// Vehicles billed past the flat block, plus billed succeeding hours.
class CloseCashSucceedingTotals {
  const CloseCashSucceedingTotals({
    this.vehicleCount = 0,
    this.billedHours = 0,
  });

  final int vehicleCount;
  final int billedHours;

  String get billedHoursLabel => '${billedHours}h';

  factory CloseCashSucceedingTotals.fromPayments(
    Iterable<TransactionPaymentSummary?> payments,
  ) {
    var vehicles = 0;
    var hours = 0;
    for (final payment in payments) {
      if (payment == null || !payment.hasSucceedingTotal) continue;
      vehicles += 1;
      hours += _billedSucceedingHours(payment);
    }
    return CloseCashSucceedingTotals(
      vehicleCount: vehicles,
      billedHours: hours,
    );
  }

  static int _billedSucceedingHours(TransactionPaymentSummary payment) {
    final extraMins = payment.durationMinutes - payment.flatBlockHours * 60;
    if (extraMins > 0) return (extraMins / 60).ceil();
    if (payment.succeedingRatePerHour > 0.009) {
      final fromRate =
          (payment.succeedingTotal / payment.succeedingRatePerHour).round();
      if (fromRate > 0) return fromRate;
    }
    return 1;
  }
}

/// Shift checkout stats for close-cash summary (aligned with dashboard when online).
class CloseCashShiftStats {
  const CloseCashShiftStats({
    required this.checkInCount,
    required this.checkoutCount,
    required this.vehiclesIn,
    required this.totalSales,
    required this.openingFloat,
    required this.vehicleTypes,
    this.succeedingVehicleCount = 0,
    this.succeedingBilledHours = 0,
  });

  final int checkInCount;
  final int checkoutCount;
  final int vehiclesIn;
  final double totalSales;
  final double openingFloat;
  final List<CloseCashVehicleTypeStat> vehicleTypes;
  final int succeedingVehicleCount;
  final int succeedingBilledHours;

  String get succeedingHoursLabel => '${succeedingBilledHours}h';

  static String vehicleTypeLabel(String rawKey) {
    final label = vehicleTypeDisplayLabel(rawKey);
    return label.isEmpty ? 'Unspecified' : label;
  }

  factory CloseCashShiftStats.fromAggregates({
    required int checkInCount,
    required int checkoutCount,
    required int vehiclesIn,
    required double totalSales,
    required double openingFloat,
    required Map<String, int> byVehicleType,
    int succeedingVehicleCount = 0,
    int succeedingBilledHours = 0,
  }) {
    final rows = <CloseCashVehicleTypeStat>[
      for (final type in VehicleBodyType.values)
        CloseCashVehicleTypeStat(
          label: type.label,
          count: byVehicleType[type.rateKey] ?? 0,
        ),
    ];
    return CloseCashShiftStats(
      checkInCount: checkInCount,
      checkoutCount: checkoutCount,
      vehiclesIn: vehiclesIn,
      totalSales: totalSales,
      openingFloat: openingFloat,
      vehicleTypes: rows,
      succeedingVehicleCount: succeedingVehicleCount,
      succeedingBilledHours: succeedingBilledHours,
    );
  }
}
