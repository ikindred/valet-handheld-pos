import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/sync/local_sync_notifier.dart';
import '../../../core/time/philippine_time.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/services/branch_config_service.dart';
import '../../../shared/widgets/branch_rates_slots_header_actions.dart';
import '../../auth/state/auth_bloc.dart';
import '../../check_in/state/check_in_cubit.dart';
import '../../check_out/domain/checkout_pricing.dart';
import '../../reports/domain/reports_format.dart';
import '../../reports/domain/reports_models.dart';
import '../../reports/domain/reports_table_filters.dart';
import '../../reports/presentation/widgets/reports_widgets.dart';
import '../../sync/state/sync_cubit.dart';
import '../../sync/state/sync_state.dart';
import '../state/dashboard_cubit.dart';
import 'widgets/dashboard_widgets.dart';

/// Home after [OpenCashScreen] — layout from Figma
/// [Valet Parking / Dashboard](https://www.figma.com/design/70RU38Zhijrag1kwt33uMp/Valet-Parking?node-id=30-453).
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  static String greetingWord() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  LocalSyncNotifier? _localSyncNotifier;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _localSyncNotifier = context.read<LocalSyncNotifier>();
      _localSyncNotifier!.addListener(_onLocalSyncChanged);
      unawaited(
        context.read<BranchConfigService>().syncFromServerForDeviceBranch(),
      );
      unawaited(context.read<DashboardCubit>().refresh());
    });
  }

  @override
  void dispose() {
    _localSyncNotifier?.removeListener(_onLocalSyncChanged);
    super.dispose();
  }

  void _onLocalSyncChanged() {
    if (!mounted) return;
    unawaited(context.read<DashboardCubit>().refresh());
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<SyncCubit, SyncState>(
      listenWhen: (_, current) => current is SyncComplete,
      listener: (context, _) {
        unawaited(context.read<DashboardCubit>().refresh());
      },
      child: BlocListener<AuthBloc, AuthState>(
        listenWhen: (prev, next) {
          if (prev is AuthAuthenticated && next is AuthAuthenticated) {
            return prev.cashSessionStatus != next.cashSessionStatus ||
                prev.userId != next.userId;
          }
          return prev.runtimeType != next.runtimeType;
        },
        listener: (context, _) {
          final c = context.read<DashboardCubit>();
          if (c.state is! DashboardInitial) {
            unawaited(c.refresh());
          }
        },
        child: Scaffold(
          backgroundColor: null,
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DashboardLeftRail(),
              Expanded(
                child: SafeArea(
                  left: false,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 720;
                      return BlocBuilder<DashboardCubit, DashboardState>(
                        builder: (context, dash) {
                          return SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const _DashboardHeaderRow(),
                                const SizedBox(height: 12),
                                _StatsRow(wide: wide, dashboard: dash),
                                const SizedBox(height: 12),
                                _ActionRow(wide: wide),
                                const SizedBox(height: 12),
                                _RecentTransactionsCard(dashboard: dash),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _firstNameFromFullName(String fullName) {
  final t = fullName.trim();
  if (t.isEmpty) return '';
  return t.split(RegExp(r'\s+')).first;
}

class _DashboardHeaderRow extends StatefulWidget {
  const _DashboardHeaderRow();

  @override
  State<_DashboardHeaderRow> createState() => _DashboardHeaderRowState();
}

class _DashboardHeaderRowState extends State<_DashboardHeaderRow> {
  String _firstName = '';
  String _siteSubtitle = '';

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final auth = context.read<AuthBloc>().state;
    final repo = context.read<AuthRepository>();
    var firstName = '';
    final prefs = await SharedPreferences.getInstance();
    final dateLabel = DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now());
    var siteLine = await repo.dateAndSiteLine(prefs, dateLabel);
    if (auth is AuthAuthenticated && auth.userId != null) {
      final id = int.tryParse(auth.userId!);
      if (id != null) {
        final acct = await repo.offlineAccountById(id);
        if (!mounted) return;
        if (acct != null) {
          firstName = _firstNameFromFullName(acct.fullName);
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _firstName = firstName;
      _siteSubtitle = siteLine;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel = DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now());
    final namePart = _firstName.isEmpty ? '…' : _firstName;
    final sub = _siteSubtitle.isEmpty ? '$dateLabel · — : —' : _siteSubtitle;

    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (prev, next) =>
          prev is AuthAuthenticated != next is AuthAuthenticated ||
          (prev is AuthAuthenticated &&
              next is AuthAuthenticated &&
              prev.userId != next.userId),
      listener: (context, state) => unawaited(_refresh()),
      child: _HeaderRow(
        greeting: '${DashboardScreen.greetingWord()}, $namePart',
        subtitle: sub,
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.greeting, required this.subtitle});

  final String greeting;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(greeting, style: DashboardStyles.greetingOf(context)),
              const SizedBox(height: 3),
              Text(subtitle, style: DashboardStyles.headerSubtitleOf(context)),
            ],
          ),
        ),
        const BranchRatesSlotsHeaderActions(),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.wide, required this.dashboard});

  final bool wide;
  final DashboardState dashboard;

  @override
  Widget build(BuildContext context) {
    if (dashboard is DashboardLoading || dashboard is DashboardInitial) {
      return const SizedBox(
        height: 88,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (dashboard is DashboardError) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          (dashboard as DashboardError).message,
          style: DashboardStyles.statHintOf(context),
        ),
      );
    }
    final d = dashboard as DashboardReady;
    final delta = d.checkInsLastHour > 0
        ? '+${d.checkInsLastHour} this hour'
        : null;
    final cards = [
      DashboardStatCard(
        title: 'Vehicles In',
        valueText: '${d.vehiclesIn}',
        deltaText: delta,
        valueColor: DashboardStyles.orange,
      ),
      DashboardStatCard(
        title: 'Checked Out',
        valueText: '${d.checkedOut}',
        subtitle: 'This shift',
      ),
      DashboardStatCard(
        title: 'Remaining Slots',
        valueText: '${d.remainingSlots}',
        subtitle: 'of ${d.totalSlots} Slots',
      ),
    ];

    if (wide) {
      // Finite row height under unbounded scroll constraints so stretch is valid.
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              Expanded(child: cards[i]),
              if (i < cards.length - 1) const SizedBox(width: 10),
            ],
          ],
        ),
      );
    }

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.75,
      children: cards,
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    const checkIn = _CheckInVehicleActionTile();

    final checkOut = DashboardActionTile(
      primary: false,
      title: 'Checkout Vehicle',
      subtitle: 'Scan QR Code or Enter Plate Number',
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppThemeColors.isDark(context)
              ? DashboardStyles.orange.withValues(alpha: 0.18)
              : DashboardStyles.railAccentBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.sensor_door_outlined,
          color: DashboardStyles.orange,
          size: 22,
        ),
      ),
      onTap: () => context.push('/check-out'),
    );

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: checkIn),
          const SizedBox(width: 10),
          Expanded(child: checkOut),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [checkIn, const SizedBox(height: 8), checkOut],
    );
  }
}

class _CheckInVehicleActionTile extends StatefulWidget {
  const _CheckInVehicleActionTile();

  @override
  State<_CheckInVehicleActionTile> createState() =>
      _CheckInVehicleActionTileState();
}

class _CheckInVehicleActionTileState extends State<_CheckInVehicleActionTile> {
  bool _reserving = false;

  Future<void> _onTap() async {
    if (_reserving) return;
    setState(() => _reserving = true);
    final cubit = context.read<CheckInCubit>();
    final ok = await cubit.prepareNewCheckInSession();
    if (!mounted) return;
    setState(() => _reserving = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not reserve a ticket number. Open a cash shift and try again.',
          ),
        ),
      );
      return;
    }
    context.push('/check-in/step-1');
  }

  @override
  Widget build(BuildContext context) {
    return DashboardActionTile(
      primary: true,
      title: 'Check in Vehicle',
      subtitle: _reserving ? 'Reserving ticket…' : 'New parking Transaction',
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.27),
          borderRadius: BorderRadius.circular(8),
        ),
        child: _reserving
            ? const Padding(
                padding: EdgeInsets.all(8),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.add_rounded, color: Colors.white, size: 24),
      ),
      onTap: _reserving ? () {} : () => unawaited(_onTap()),
    );
  }
}

class _RecentTransactionsCard extends StatefulWidget {
  const _RecentTransactionsCard({required this.dashboard});

  final DashboardState dashboard;

  @override
  State<_RecentTransactionsCard> createState() =>
      _RecentTransactionsCardState();
}

class _RecentTransactionsCardState extends State<_RecentTransactionsCard> {
  final _searchCtrl = TextEditingController();
  String _statusFilter = 'All Status';
  Timer? _searchDebounce;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() {});
    });
  }

  Future<void> _handleRefresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await context.read<DashboardCubit>().refresh();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  static ReportsTicketRow _toReportsRow(DashboardRecentTx tx) {
    final now = PhilippineTime.now();
    final timeIn = tx.timeIn ?? now;
    final timeOut = tx.timeOut;
    final duration = timeOut != null
        ? timeOut.difference(timeIn)
        : now.difference(timeIn);
    final reportsStatus = tx.status == DashboardRecentStatus.parked
        ? ReportsTicketRowStatus.parked
        : ReportsTicketRowStatus.checkedOut;

    return ReportsTicketRow(
      ticketId: tx.ticketNumber,
      serverTransactionId: tx.ticketId,
      plate: tx.plateNumber.isNotEmpty ? tx.plateNumber : tx.plate,
      vrNo: tx.vrNo,
      vehicle: tx.line1,
      timeIn: timeIn,
      timeOut: timeOut,
      duration: duration,
      slot: tx.slot,
      hasPendingVoid: tx.hasPendingVoid,
      isVoided: tx.isVoided,
      status: reportsStatus,
      isSynced: tx.isSynced,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = widget.dashboard;
    final txRows = switch (dashboard) {
      DashboardReady(:final recent) => recent,
      _ => const <DashboardRecentTx>[],
    };

    if (dashboard is DashboardLoading || dashboard is DashboardInitial) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: DashboardStyles.cardDecorationOf(context),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    final rows = ReportsTableFilters.apply(
      rows: txRows.map(_toReportsRow).toList(),
      search: _searchCtrl.text,
      statusFilter: _statusFilter,
      flatBlockHours: CheckoutPricing.defaultFlatBlockHours,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportsTransactionsFilterBar(
          searchController: _searchCtrl,
          statusFilter: _statusFilter,
          showDateFilter: false,
          onStatusFilterChanged: (v) {
            setState(() => _statusFilter = v);
          },
        ),
        const SizedBox(height: 12),
        ReportsTransactionsTableCard(
          rowCount: rows.length,
          rows: rows,
          dateLabel: DateFormat('MMM d, yyyy').format(PhilippineTime.now()),
          onRefresh: _handleRefresh,
          isRefreshing: _refreshing,
          onRowTap: (row) {
            final id = row.detailId.trim();
            if (id.isEmpty) return;
            context.push('/dashboard/ticket/${Uri.encodeComponent(id)}');
          },
        ),
      ],
    );
  }
}
