import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/routing/router_refresh_notifier.dart';
import '../../data/repositories/auth_repository.dart';
import 'state/auth_bloc.dart';

/// Keeps [AuthBloc.cashSessionStatus] aligned with the local `shifts` table when
/// [ShiftService] mutates (e.g. online revalidate closed a stale open shift).
class AuthCashSessionDbSync extends StatefulWidget {
  const AuthCashSessionDbSync({super.key, required this.child});

  final Widget child;

  @override
  State<AuthCashSessionDbSync> createState() => _AuthCashSessionDbSyncState();
}

class _AuthCashSessionDbSyncState extends State<AuthCashSessionDbSync> {
  RouterRefreshNotifier? _refresh;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.read<RouterRefreshNotifier>();
    if (!identical(_refresh, next)) {
      _refresh?.removeListener(_syncFromDb);
      _refresh = next;
      _refresh!.addListener(_syncFromDb);
    }
  }

  @override
  void dispose() {
    _refresh?.removeListener(_syncFromDb);
    super.dispose();
  }

  Future<void> _syncFromDb() async {
    if (!mounted) return;
    final auth = context.read<AuthBloc>().state;
    if (auth is! AuthAuthenticated) return;
    final localUserId = int.tryParse(auth.userId ?? '');
    if (localUserId == null) return;

    final open = await context.read<AuthRepository>().getOpenShiftForUser(
      localUserId,
    );
    if (!mounted) return;
    final currentAuth = context.read<AuthBloc>().state;
    if (currentAuth is! AuthAuthenticated ||
        currentAuth.userId != auth.userId) {
      return;
    }
    final dbOpen = open != null;
    final blocOpen = currentAuth.cashSessionStatus == CashSessionStatus.open;
    if (dbOpen == blocOpen) return;

    context.read<AuthBloc>().add(
      AuthCashSessionUpdated(
        dbOpen ? CashSessionStatus.open : CashSessionStatus.closed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
