import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../brand/brand.dart';
import '../config/theme.dart';
import '../di/locator.dart' as di;
import '../l10n/app_localizations.dart';
import '../services/agent_action_audit_service.dart';
import '../services/agent_runtime/agent_runtime_client.dart';
import '../services/connection_manager_service.dart';
import '../services/gui_automation_service.dart';

class GuiAutomationScreen extends StatefulWidget {
  const GuiAutomationScreen({super.key, this.service});

  /// Injected in tests. The settings screen builds one from the selected harness.
  final GuiAutomationService? service;

  @override
  State<GuiAutomationScreen> createState() => _GuiAutomationScreenState();
}

class _GuiAutomationScreenState extends State<GuiAutomationScreen> {
  late final GuiAutomationService _service;
  bool _ownsService = false;

  @override
  void initState() {
    super.initState();
    final injected = widget.service;
    if (injected != null) {
      _service = injected;
    } else {
      _ownsService = true;
      _service = GuiAutomationService(
        harness: _selectedHarness(),
        recordAudit: _recordAudit,
      );
    }
    _service.addListener(_onService);
    _service.load();
  }

  @override
  void dispose() {
    _service.removeListener(_onService);
    if (_ownsService) {
      _service.dispose();
    }
    super.dispose();
  }

  void _onService() {
    if (mounted) setState(() {});
  }

  AgentRuntimeKind? _selectedHarness() {
    if (!di.serviceLocator.isRegistered<ConnectionManagerService>()) {
      return null;
    }
    final manager = di.serviceLocator<ConnectionManagerService>();
    final client = manager.activeRuntimeClient;
    if (client != null) return client.identity.kind;
    if (manager.currentBackend == BackendType.hermes) {
      return AgentRuntimeKind.hermes;
    }
    return null;
  }

  Future<void> _recordAudit({
    required bool granted,
    required String harnessName,
  }) async {
    if (!di.serviceLocator.isRegistered<AgentActionAuditService>()) {
      throw StateError('audit log unavailable');
    }
    await di.serviceLocator<AgentActionAuditService>().record(
      action: 'gui.harness_consent',
      dataTouched: 'desktop',
      authorizationStatus: granted
          ? AgentAuditAuthorization.authorized
          : AgentAuditAuthorization.denied,
      outcome: AgentAuditOutcome.success,
      details: <String, dynamic>{
        'harness': harnessName,
        'owner': 'harness_plugin',
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.guiTitle),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _service.offered
                    ? _consentBody(context, l10n)
                    : _offBody(context, l10n),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _offBody(BuildContext context, AppLocalizations l10n) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.block, color: AppTheme.colorsOf(context).warning),
        const SizedBox(width: 8),
        Expanded(child: Text(l10n.guiActionsUnavailable)),
      ],
    );
  }

  Widget _consentBody(BuildContext context, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.guiLocalRuntime(Brand.current.productName)),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.guiHarnessConsent),
          value: _service.consentGranted,
          onChanged:
              _service.stateAvailable ? (value) => _service.setConsent(value) : null,
        ),
        if (!_service.stateAvailable)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l10n.guiStateUnavailable),
          ),
        if (_service.consentGranted) Text(l10n.guiHarnessAllowed),
        if (_service.stateFailed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l10n.guiStateWriteFailed),
          ),
        if (_service.auditFailed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l10n.guiAuditUnavailable),
          ),
      ],
    );
  }
}
