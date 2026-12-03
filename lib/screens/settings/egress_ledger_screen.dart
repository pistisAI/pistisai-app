import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../database/drift_local_brain.dart';
import '../../di/locator.dart' as di;
import '../../l10n/app_localizations.dart';
import '../../services/egress_guard.dart';
import '../../services/egress_ledger_service.dart';

enum _LedgerFilter { all, allowed, blocked }

/// Read-only view of the on-device egress ledger (#1347).
///
/// Lists, newest first, which hosts the app contacted or refused to contact.
/// The list is read from the local database only: there is no export, share
/// or upload action.
class EgressLedgerScreen extends StatefulWidget {
  const EgressLedgerScreen({super.key, this.ledger});

  /// Test seam; defaults to the registered [EgressLedgerService].
  final EgressLedgerService? ledger;

  @override
  State<EgressLedgerScreen> createState() => _EgressLedgerScreenState();
}

class _EgressLedgerScreenState extends State<EgressLedgerScreen> {
  _LedgerFilter _filter = _LedgerFilter.all;
  List<EgressLedgerData>? _rows;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ledger = widget.ledger ?? di.serviceLocator<EgressLedgerService>();
      // Make sure entries still queued for writing are visible.
      await ledger.flush();
      final rows = await ledger.list();
      if (mounted) {
        setState(() {
          _rows = rows;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  String _reasonLabel(AppLocalizations l10n, String reason) {
    if (reason == EgressReason.local.name) return l10n.egressLedgerReasonLocal;
    if (reason == EgressReason.registered.name) {
      return l10n.egressLedgerReasonRegistered;
    }
    if (reason == EgressReason.userConfigured.name) {
      return l10n.egressLedgerReasonUserConfigured;
    }
    if (reason == EgressReason.unregistered.name) {
      return l10n.egressLedgerReasonUnregistered;
    }
    return reason;
  }

  String _time(BuildContext context, DateTime utc) {
    final local = utc.toLocal();
    final m = MaterialLocalizations.of(context);
    return '${m.formatShortDate(local)} '
        '${m.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final rows = _rows;
    final visible = rows == null
        ? const <EgressLedgerData>[]
        : rows.where((r) {
            switch (_filter) {
              case _LedgerFilter.all:
                return true;
              case _LedgerFilter.allowed:
                return r.allowed;
              case _LedgerFilter.blocked:
                return !r.allowed;
            }
          }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.egressLedgerTitle),
        leading: BackButton(onPressed: () => context.go('/settings/general')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l10n.egressLedgerRefresh,
            onPressed: _load,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              l10n.egressLedgerLocalNote,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<_LedgerFilter>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: _LedgerFilter.all,
                  label: Text(l10n.egressLedgerFilterAll),
                ),
                ButtonSegment(
                  value: _LedgerFilter.allowed,
                  label: Text(l10n.egressLedgerFilterAllowed),
                ),
                ButtonSegment(
                  value: _LedgerFilter.blocked,
                  label: Text(l10n.egressLedgerFilterBlocked),
                ),
              ],
              selected: {_filter},
              onSelectionChanged: (s) => setState(() => _filter = s.first),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _body(context, l10n, visible)),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    List<EgressLedgerData> v,
  ) {
    if (_failed) return _message(l10n.egressLedgerLoadFailed);
    if (_rows == null) return const Center(child: CircularProgressIndicator());
    if (_rows!.isEmpty) return _message(l10n.egressLedgerEmpty);
    if (v.isEmpty) return _message(l10n.egressLedgerEmptyFiltered);
    return ListView.separated(
      itemCount: v.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final r = v[i];
        return ListTile(
          leading: Icon(
            r.allowed ? Icons.check_circle_outline : Icons.block,
            color: r.allowed ? null : Theme.of(context).colorScheme.error,
          ),
          title: Text(r.host),
          subtitle: Text(
            '${_reasonLabel(l10n, r.reason)}\n'
            '${_time(context, r.timestamp)}',
          ),
          trailing: Text(
            r.allowed ? l10n.egressLedgerAllowed : l10n.egressLedgerBlocked,
          ),
          isThreeLine: true,
        );
      },
    );
  }

  Widget _message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}
