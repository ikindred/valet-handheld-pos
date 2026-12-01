import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/unsynced_cloud_icon.dart';
import '../../../dashboard/presentation/widgets/dashboard_widgets.dart';
import '../../domain/reports_format.dart';
import '../../domain/reports_models.dart';

/// Reports typography and colors — Figma Transactions (node 76-2680).
abstract final class ReportsStyles {
  /// Shared height for search, dropdowns, and date field (Figma filter row).
  static const double filterControlHeight = 40;

  static const Color infoBlue = Color(0xFF2980B9);
  static const Color longStayOrange = Color(0xFFF59E0B);
  static const Color rowDivider = Color(0x1F000000);

  static TextStyle tabActive() => GoogleFonts.poppins(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
    color: DashboardStyles.orange,
    height: 1.2,
  );

  static TextStyle cardSectionTitle() => DashboardStyles.sectionTitle();

  static TextStyle filterHint() => DashboardStyles.statHint();

  static TextStyle filterValue() => DashboardStyles.transactionLine();

  static TextStyle ticketId() => DashboardStyles.transactionLinePrimary()
      .copyWith(color: DashboardStyles.orange, fontSize: 10);

  static TextStyle tableHeader() => GoogleFonts.poppins(
    fontSize: 9,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.3,
    color: AppColors.textSecondary,
    height: 1.2,
  );

  static TextStyle tableCell() =>
      DashboardStyles.transactionLine().copyWith(fontSize: 11);

  static TextStyle durationNormal() =>
      DashboardStyles.transactionLine().copyWith(color: DashboardStyles.green);

  static TextStyle durationWarning() =>
      DashboardStyles.transactionLine().copyWith(color: longStayOrange);

  static BoxDecoration filterBoxDecoration({Color? fill}) {
    return BoxDecoration(
      color: fill ?? Colors.white,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Colors.black.withValues(alpha: 0.13)),
    );
  }

  static BoxDecoration filterBoxDecorationOf(
    BuildContext context, {
    Color? fill,
  }) {
    final c = AppThemeColors.of(context);
    return BoxDecoration(
      color: fill ?? c.inputFill,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: c.cardBorder),
    );
  }

  static TextStyle tableHeaderOf(BuildContext context) =>
      tableHeader().copyWith(color: AppThemeColors.of(context).textSecondary);

  static TextStyle tableCellOf(BuildContext context) => GoogleFonts.poppins(
    fontSize: 11,
    fontWeight: FontWeight.w400,
    color: AppThemeColors.of(context).textSecondary,
    height: 1.25,
  );

  static TextStyle filterValueOf(BuildContext context) => GoogleFonts.poppins(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppThemeColors.of(context).textPrimary,
    height: 1.25,
  );

  static TextStyle ticketIdOf(BuildContext context) => GoogleFonts.poppins(
    fontSize: 10,
    fontWeight: FontWeight.w600,
    color: DashboardStyles.orange,
    height: 1.2,
  );

  static TextStyle cardSectionTitleOf(BuildContext context) =>
      DashboardStyles.sectionTitleOf(context);

  static const _noBorder = InputBorder.none;
}

/// Fixed 40px shell — border on the container, not [InputDecorator] (avoids uneven heights).
class _FilterControlShell extends StatelessWidget {
  const _FilterControlShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final h = ReportsStyles.filterControlHeight;
    return SizedBox(
      height: h,
      child: DecoratedBox(
        decoration: ReportsStyles.filterBoxDecorationOf(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(alignment: Alignment.centerLeft, child: child),
        ),
      ),
    );
  }
}

/// Active “TRANSACTIONS” tab strip (Figma sub-nav; single tab after Today/Cash removed).
class ReportsTransactionsTabStrip extends StatelessWidget {
  const ReportsTransactionsTabStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final tc = AppThemeColors.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: tc.cardBorder)),
      ),
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 10),
              child: Text('TRANSACTIONS', style: ReportsStyles.tabActive()),
            ),
            Container(height: 3, color: DashboardStyles.orange),
          ],
        ),
      ),
    );
  }
}

/// Search, status, date range — sits above the table card (Figma 76-2680).
class ReportsTransactionsFilterBar extends StatelessWidget {
  const ReportsTransactionsFilterBar({
    super.key,
    required this.searchController,
    required this.statusFilter,
    this.dateRangeLabel,
    this.onStatusFilterChanged,
    this.onDateRangeTap,
    this.onDateRangeClear,
    this.showDateFilter = true,
  });

  final TextEditingController searchController;
  final String statusFilter;
  final String? dateRangeLabel;
  final ValueChanged<String>? onStatusFilterChanged;
  final VoidCallback? onDateRangeTap;
  final VoidCallback? onDateRangeClear;
  final bool showDateFilter;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final stacked = c.maxWidth < 640;
        final search = _FilterControlShell(
          child: TextField(
            controller: searchController,
            style: ReportsStyles.filterValueOf(context),
            maxLines: 1,
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              hintText: 'Search',
              hintStyle: ReportsStyles.filterHint(),
              isDense: true,
              isCollapsed: true,
              border: ReportsStyles._noBorder,
              enabledBorder: ReportsStyles._noBorder,
              focusedBorder: ReportsStyles._noBorder,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        );

        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              search,
              const SizedBox(height: 8),
              _FilterDropdown(
                value: statusFilter,
                items: const [
                  'All Status',
                  'Parked',
                  'Long Stay',
                  'Checked Out',
                ],
                onChanged: onStatusFilterChanged,
              ),
              if (showDateFilter) ...[
                const SizedBox(height: 8),
                _DateRangeField(
                  label: dateRangeLabel,
                  onTap: onDateRangeTap,
                  onClear: onDateRangeClear,
                ),
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(flex: 5, child: search),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: _FilterDropdown(
                value: statusFilter,
                items: const [
                  'All Status',
                  'Parked',
                  'Long Stay',
                  'Checked Out',
                ],
                onChanged: onStatusFilterChanged,
              ),
            ),
            if (showDateFilter) ...[
              const SizedBox(width: 8),
              Expanded(
                flex: 4,
                child: _DateRangeField(
                  label: dateRangeLabel,
                  onTap: onDateRangeTap,
                  onClear: onDateRangeClear,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class ReportsTransactionsTableCard extends StatelessWidget {
  const ReportsTransactionsTableCard({
    super.key,
    required this.rowCount,
    required this.rows,
    this.onRowTap,
    this.onRefresh,
    this.isRefreshing = false,
    this.dateLabel,
  });

  final int rowCount;
  final List<ReportsTicketRow> rows;
  final void Function(ReportsTicketRow row)? onRowTap;
  final VoidCallback? onRefresh;
  final bool isRefreshing;
  final String? dateLabel;

  @override
  Widget build(BuildContext context) {
    final trimmedDateLabel = dateLabel?.trim() ?? '';
    final hasDateLabel = trimmedDateLabel.isNotEmpty;

    return Container(
      width: double.infinity,
      decoration: DashboardStyles.cardDecorationOf(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'TRANSACTIONS ($rowCount)'.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ReportsStyles.cardSectionTitleOf(context),
                  ),
                ),
                const SizedBox(width: 12),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasDateLabel)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            trimmedDateLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: ReportsStyles.filterHint(),
                          ),
                        ),
                      ),
                    if (onRefresh != null)
                      IconButton(
                        onPressed: isRefreshing ? null : onRefresh,
                        tooltip: 'Refresh',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        icon: isRefreshing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                LucideIcons.refreshCw,
                                size: 18,
                                color: DashboardStyles.grey500,
                              ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              child: Text(
                'No tickets to show.',
                textAlign: TextAlign.center,
                style: ReportsStyles.filterHint(),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Divider(
                height: 1,
                thickness: 1,
                color: ReportsStyles.rowDivider,
              ),
            ),
          if (rows.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: _ReportsTransactionsTable(rows: rows, onRowTap: onRowTap),
            ),
        ],
      ),
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.value,
    required this.items,
    this.onChanged,
  });

  final String value;
  final List<String> items;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return _FilterControlShell(
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          style: ReportsStyles.filterValueOf(context),
          icon: Icon(
            Icons.expand_more,
            color: DashboardStyles.grey500,
            size: 20,
          ),
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: onChanged == null ? null : (v) => onChanged!(v ?? value),
        ),
      ),
    );
  }
}

class _DateRangeField extends StatelessWidget {
  const _DateRangeField({this.label, this.onTap, this.onClear});

  final String? label;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final hasLabel = label != null && label!.trim().isNotEmpty;
    return _FilterControlShell(
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  hasLabel ? label!.trim() : 'mm/dd/yyyy - mm/dd/yyyy',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: hasLabel
                      ? ReportsStyles.filterValueOf(
                          context,
                        ).copyWith(fontSize: 11)
                      : ReportsStyles.filterHint().copyWith(fontSize: 11),
                ),
              ),
            ),
          ),
          if (hasLabel && onClear != null)
            Tooltip(
              message: 'Clear dates',
              child: InkWell(
                onTap: onClear,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: DashboardStyles.grey500,
                  ),
                ),
              ),
            ),
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: DashboardStyles.grey500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportsTransactionsTable extends StatelessWidget {
  const _ReportsTransactionsTable({required this.rows, this.onRowTap});

  final List<ReportsTicketRow> rows;
  final void Function(ReportsTicketRow row)? onRowTap;

  static const _headers = [
    'Ticket',
    'Plate',
    'VR No',
    'Vehicle',
    'Time In',
    'Check Out',
    'Duration',
    'Slot',
    'Status',
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 520) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: c.maxWidth),
              child: _FixedTable(rows: rows, onRowTap: onRowTap),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeaderRow(),
            ...List.generate(rows.length, (i) {
              return Column(
                children: [
                  _DataRow(row: rows[i], onTap: onRowTap),
                  if (i < rows.length - 1)
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: ReportsStyles.rowDivider,
                    ),
                ],
              );
            }),
          ],
        );
      },
    );
  }
}

class _HeaderRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          for (var i = 0; i < _ReportsTransactionsTable._headers.length; i++)
            Expanded(
              flex: _flexForColumn(i),
              child: Padding(
                padding: EdgeInsets.only(
                  right: i < _ReportsTransactionsTable._headers.length - 1
                      ? 8
                      : 0,
                ),
                child: Text(
                  _ReportsTransactionsTable._headers[i],
                  style: ReportsStyles.tableHeaderOf(context),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DataRow extends StatelessWidget {
  const _DataRow({required this.row, this.onTap});

  final ReportsTicketRow row;
  final void Function(ReportsTicketRow row)? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: _flexForColumn(0),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _TicketIdCell(row: row),
            ),
          ),
          Expanded(
            flex: _flexForColumn(1),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _PlateBadge(plate: row.plate),
              ),
            ),
          ),
          Expanded(
            flex: _flexForColumn(2),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                row.vrNo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ReportsStyles.tableCellOf(context),
              ),
            ),
          ),
          Expanded(
            flex: _flexForColumn(3),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                row.vehicle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: ReportsStyles.tableCellOf(context),
              ),
            ),
          ),
          Expanded(
            flex: _flexForColumn(4),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                row.timeInLabel,
                style: ReportsStyles.tableCellOf(context),
              ),
            ),
          ),
          Expanded(
            flex: _flexForColumn(5),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                row.timeOutLabel,
                style: ReportsStyles.tableCellOf(context),
              ),
            ),
          ),
          Expanded(
            flex: _flexForColumn(6),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _DurationCell(row: row),
            ),
          ),
          Expanded(
            flex: _flexForColumn(7),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(row.slot, style: ReportsStyles.tableCellOf(context)),
            ),
          ),
          Expanded(
            flex: _flexForColumn(8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: _StatusPaymentCell(row: row),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onTap!(row),
        borderRadius: BorderRadius.circular(6),
        child: content,
      ),
    );
  }
}

int _flexForColumn(int index) => switch (index) {
  0 => 12, // Ticket
  1 => 9, // Plate
  2 => 9, // VR No
  3 => 12, // Vehicle
  4 => 7, // Time In
  5 => 7, // Check Out
  6 => 7, // Duration
  7 => 6, // Slot
  _ => 9, // Status
};

class _FixedTable extends StatelessWidget {
  const _FixedTable({required this.rows, this.onRowTap});

  final List<ReportsTicketRow> rows;
  final void Function(ReportsTicketRow row)? onRowTap;

  @override
  Widget build(BuildContext context) {
    const colW = <double>[96, 88, 76, 110, 58, 58, 58, 48, 96];
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: {
        for (var i = 0; i < colW.length; i++) i: FixedColumnWidth(colW[i]),
      },
      children: [
        TableRow(
          children: _ReportsTransactionsTable._headers
              .map(
                (h) => Padding(
                  padding: const EdgeInsets.only(bottom: 8, right: 8),
                  child: Text(h, style: ReportsStyles.tableHeaderOf(context)),
                ),
              )
              .toList(),
        ),
        ...rows.map(
          (r) => TableRow(
            children: [
              _cell(_maybeTap(r, _TicketIdCell(row: r))),
              _cell(_maybeTap(r, _PlateBadge(plate: r.plate))),
              _cell(
                _maybeTap(
                  r,
                  Text(
                    r.vrNo,
                    style: ReportsStyles.tableCellOf(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              _cell(
                _maybeTap(
                  r,
                  Text(
                    r.vehicle,
                    style: ReportsStyles.tableCellOf(context),
                    maxLines: 2,
                  ),
                ),
              ),
              _cell(
                _maybeTap(
                  r,
                  Text(
                    r.timeInLabel,
                    style: ReportsStyles.tableCellOf(context),
                  ),
                ),
              ),
              _cell(
                _maybeTap(
                  r,
                  Text(
                    r.timeOutLabel,
                    style: ReportsStyles.tableCellOf(context),
                  ),
                ),
              ),
              _cell(_maybeTap(r, _DurationCell(row: r))),
              _cell(
                _maybeTap(
                  r,
                  Text(r.slot, style: ReportsStyles.tableCellOf(context)),
                ),
              ),
              _cell(_maybeTap(r, _StatusPaymentCell(row: r))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cell(Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, right: 8),
      child: child,
    );
  }

  Widget _maybeTap(ReportsTicketRow r, Widget child) {
    if (onRowTap == null) return child;
    return InkWell(
      onTap: () => onRowTap!(r),
      borderRadius: BorderRadius.circular(4),
      child: child,
    );
  }
}

class _TicketIdCell extends StatelessWidget {
  const _TicketIdCell({required this.row});

  final ReportsTicketRow row;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (!row.isSynced) ...[
          const UnsyncedCloudIcon(),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            row.ticketId,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ReportsStyles.ticketIdOf(context),
          ),
        ),
      ],
    );
  }
}

class _PlateBadge extends StatelessWidget {
  const _PlateBadge({required this.plate});

  final String plate;

  @override
  Widget build(BuildContext context) {
    final tc = AppThemeColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tc.plateBadgeBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: DashboardStyles.plateBlue),
      ),
      child: Text(
        plate,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DashboardStyles.plateBadge().copyWith(fontSize: 11),
      ),
    );
  }
}

class _DurationCell extends StatelessWidget {
  const _DurationCell({required this.row});

  final ReportsTicketRow row;

  @override
  Widget build(BuildContext context) {
    final label = row.durationLabel;
    final warn = row.isLongStay;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (warn)
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: Icon(
              Icons.warning_amber_rounded,
              size: 14,
              color: ReportsStyles.longStayOrange,
            ),
          ),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: warn
                ? ReportsStyles.durationWarning()
                : ReportsStyles.durationNormal(),
          ),
        ),
      ],
    );
  }
}

class _StatusPaymentCell extends StatelessWidget {
  const _StatusPaymentCell({required this.row});

  final ReportsTicketRow row;

  @override
  Widget build(BuildContext context) {
    final suppressStatus = row.hasPendingVoid || row.isVoided;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!suppressStatus) _StatusBadge(status: row.status),
        if (row.isVoided) ...[
          if (!suppressStatus) const SizedBox(height: 4),
          _VoidedBadge(),
        ] else if (row.hasPendingVoid) ...[
          if (!suppressStatus) const SizedBox(height: 4),
          _VoidPendingBadge(),
        ],
      ],
    );
  }
}

class _VoidPendingBadge extends StatelessWidget {
  const _VoidPendingBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: const Color(0xFFFCD34D)),
      ),
      child: Text(
        'Void queued',
        style: GoogleFonts.poppins(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: const Color(0xFFB45309),
          height: 1.1,
        ),
      ),
    );
  }
}

class _VoidedBadge extends StatelessWidget {
  const _VoidedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Text(
        'Voided',
        style: GoogleFonts.poppins(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: const Color(0xFFDC2626),
          height: 1.1,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final ReportsTicketRowStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      ReportsTicketRowStatus.parked => ReportsStyles.infoBlue,
      ReportsTicketRowStatus.longStay => ReportsStyles.longStayOrange,
      ReportsTicketRowStatus.checkedOut => const Color(0xFF6E7584),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppThemeColors.of(context).chipBg,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: color),
      ),
      child: Text(
        status.label,
        style: GoogleFonts.poppins(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: color,
          height: 1.1,
        ),
      ),
    );
  }
}
