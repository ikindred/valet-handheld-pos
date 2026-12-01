import '../../../core/api/transaction_payment_fields.dart';
import '../../../core/api/void_audit_info.dart';
import '../../../core/formatting/valet_type_format.dart';
import '../../../core/time/philippine_time.dart';
import 'reports_format.dart';
import 'reports_models.dart';

/// Paginated `GET /api/v1/reports/transactions` response.
class ReportsTransactionsPage {
  const ReportsTransactionsPage({
    required this.total,
    required this.page,
    required this.limit,
    required this.totalPages,
    required this.rows,
  });

  static const empty = ReportsTransactionsPage(
    total: 0,
    page: 1,
    limit: 20,
    totalPages: 0,
    rows: [],
  );

  final int total;
  final int page;
  final int limit;
  final int totalPages;
  final List<ReportsTicketRow> rows;

  bool get hasMore => page < totalPages;

  factory ReportsTransactionsPage.fromJson(
    dynamic data, {
    DateTime? clockDateAnchor,
  }) {
    if (data is! Map) return empty;
    final m = Map<String, dynamic>.from(data);
    final rawRows = m['data'];
    final list = rawRows is List ? rawRows : const [];
    return ReportsTransactionsPage(
      total: _int(m['total']),
      page: _int(m['page'], fallback: 1),
      limit: _int(m['limit'], fallback: 20),
      totalPages: _int(m['totalPages'] ?? m['total_pages']),
      rows: [
        for (final e in list)
          if (e is Map)
            ReportsTicketRowMapper.fromApi(
              Map<String, dynamic>.from(e),
              clockDateAnchor: clockDateAnchor,
            ),
      ],
    );
  }

  static int _int(dynamic v, {int fallback = 0}) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }
}

abstract final class ReportsTicketRowMapper {
  static ReportsTicketRow fromApi(
    Map<String, dynamic> json, {
    DateTime? clockDateAnchor,
  }) {
    final serverId = _str(json['id']);
    final ticketNumber = _str(json['ticket_number'] ?? json['ticketNumber']);
    final plate = _str(json['plate_number'] ?? json['plateNumber']);
    final vrNo = _vrNo(json);
    final vehicleRaw = _str(json['vehicle']);
    final color = _str(json['color']);
    final vehicle = _vehicleLine(vehicleRaw, color);
    final timeInRaw = _str(json['time_in'] ?? json['timeIn']);
    final timeOutRaw = _str(json['time_out'] ?? json['timeOut']);
    final checkInDateAnchor = _dateAnchor(json) ?? clockDateAnchor;
    final checkOutDateAnchor = _checkoutDateAnchor(json) ?? checkInDateAnchor;
    final resolvedTimeIn = _timeWithDateAnchor(timeInRaw, checkInDateAnchor);
    final resolvedTimeOut = _timeWithDateAnchor(timeOutRaw, checkOutDateAnchor);
    final durationDisplay = _str(
      json['duration_display'] ?? json['durationDisplay'],
    );
    final durationMinutes = _int(
      json['duration_minutes'] ?? json['durationMinutes'],
    );
    final slot = _str(json['slot']);
    final statusRaw = _str(json['status']).toLowerCase();
    final amount = _double(json['amount']);
    final cashTendered = TransactionPaymentFields.cashTenderedFrom(json);
    final voidAudit = VoidAuditInfo.tryFromJson(json);
    final cashierIdRaw = _str(json['cashier_id'] ?? json['user_id']);
    final valetTypeLabel = ValetTypeFormat.labelIfPresent(
      ValetTypeFormat.rawFromTransaction(json),
    );
    final includedInCloseCash =
        json['included_in_close_cash'] == true ||
        json['includedInCloseCash'] == true;
    final isExpress =
        json['is_express'] == true ||
        json['isExpress'] == true ||
        json['is_express_cashier'] == true ||
        json['isExpressCashier'] == true;

    return ReportsTicketRow(
      ticketId: ticketNumber.isEmpty ? '—' : ticketNumber,
      serverTransactionId: serverId.isEmpty ? null : serverId,
      plate: plate.isEmpty ? '—' : plate,
      vrNo: vrNo.isEmpty ? '—' : vrNo,
      vehicle: vehicle.isEmpty ? '—' : vehicle,
      timeIn: resolvedTimeIn,
      timeInDisplay: timeInRaw.isEmpty
          ? null
          : _isClockOnly(timeInRaw) && checkInDateAnchor != null
          ? PhilippineTime.formatIso(resolvedTimeIn)
          : timeInRaw,
      timeOut: timeOutRaw.isEmpty ? null : resolvedTimeOut,
      duration: Duration(minutes: durationMinutes.clamp(0, 1 << 20)),
      durationDisplay: durationDisplay.isEmpty ? null : durationDisplay,
      slot: slot.isEmpty ? '—' : slot,
      status: _statusFromApi(statusRaw),
      fee: amount,
      cashTendered: cashTendered,
      hasPendingVoid: false,
      isVoided:
          VoidAuditInfo.isVoidStatus(statusRaw) ||
          voidAudit?.isPopulated == true,
      cashierId: cashierIdRaw.isEmpty ? null : cashierIdRaw,
      valetTypeLabel: valetTypeLabel,
      includedInCloseCash: includedInCloseCash,
      isExpress: isExpress,
    );
  }

  static String _vehicleLine(String vehicle, String color) {
    if (vehicle.isEmpty && color.isEmpty) return '';
    if (vehicle.isEmpty) return color;
    if (color.isEmpty) return vehicle;
    return '$vehicle · $color';
  }

  static DateTime _timeInAsToday(String raw) =>
      PhilippineTime.fromApiClock(raw);

  static DateTime _timeWithDateAnchor(String raw, DateTime? anchor) {
    final parsed = _timeInAsToday(raw);
    if (anchor == null || !_isClockOnly(raw)) return parsed;
    return DateTime(
      anchor.year,
      anchor.month,
      anchor.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
    );
  }

  static DateTime? _dateAnchor(Map<String, dynamic> json) {
    for (final key in const [
      'start_date',
      'startDate',
      'valet_date',
      'valetDate',
      'transaction_date',
      'transactionDate',
      'created_at',
      'createdAt',
    ]) {
      final parsed = _dateAnchorValue(json[key]);
      if (parsed != null) return parsed;
    }
    return null;
  }

  static DateTime? _checkoutDateAnchor(Map<String, dynamic> json) {
    for (final key in const ['checkout_timestamp', 'checkoutTimestamp']) {
      final parsed = _dateAnchorValue(json[key]);
      if (parsed != null) return parsed;
    }
    return null;
  }

  static DateTime? _dateAnchorValue(dynamic value) {
    if (value == null || (value is Map && value.isEmpty)) return null;
    if (value is num) return _dateFromUnix(value.toInt());
    final raw = value.toString().trim();
    if (raw.isEmpty || _isClockOnly(raw)) return null;
    final unix = int.tryParse(raw);
    if (unix != null) return _dateFromUnix(unix);
    return PhilippineTime.fromApiIso(raw);
  }

  static DateTime _dateFromUnix(int value) {
    final seconds = value.abs() >= 100000000000 ? value ~/ 1000 : value;
    return PhilippineTime.fromUnixSeconds(seconds);
  }

  static bool _isClockOnly(String raw) => RegExp(
    r'^\d{1,2}:\d{2}(?::\d{2})?(?:\s*[AP]M)?$',
    caseSensitive: false,
  ).hasMatch(raw.trim());

  static ReportsTicketRowStatus _statusFromApi(String raw) {
    return switch (raw) {
      'long_stay' || 'longstay' => ReportsTicketRowStatus.longStay,
      'completed' ||
      'complete' ||
      'checked_out' => ReportsTicketRowStatus.checkedOut,
      'lost' => ReportsTicketRowStatus.checkedOut,
      'void' || 'voided' => ReportsTicketRowStatus.checkedOut,
      'parked' => ReportsTicketRowStatus.parked,
      'active' => ReportsTicketRowStatus.parked,
      _ => ReportsTicketRowStatus.parked,
    };
  }

  static String _vrNo(Map<String, dynamic> json) {
    final top = _str(json['vr_no'] ?? json['vrNo']);
    if (top.isNotEmpty) return top;
    final vehicle = json['vehicle'];
    if (vehicle is Map) {
      final m = Map<String, dynamic>.from(vehicle);
      return _str(m['vr_no'] ?? m['vrNo']);
    }
    return '';
  }

  static String _str(dynamic v) {
    if (v == null) return '';
    if (v is Map && v.isEmpty) return '';
    return v.toString().trim();
  }

  static int _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  static double? _double(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }
}
