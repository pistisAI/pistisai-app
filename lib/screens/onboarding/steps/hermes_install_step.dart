import 'package:flutter/material.dart';
import 'package:pistisai/brand/brand.dart';
import 'package:pistisai/config/theme.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_installer.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:provider/provider.dart';

enum _Phase { checking, ready, installing, done }

/// Offers to install the supported Hermes on this computer.
///
/// Opening this step only looks (nothing is downloaded). The install starts
/// when the user presses the Install button, and can be cancelled while it
/// runs. The result is the readiness report: what was installed, which model
/// is loaded, and whether Hermes is ready. The step never blocks Next: a user
/// with their own Hermes can continue, and the connection test that follows
/// checks the real endpoint.
class HermesInstallStep extends StatefulWidget {
  const HermesInstallStep({super.key, this.installer});

  /// Override for tests; production uses the wizard's installer.
  final HermesInstaller? installer;

  @override
  State<HermesInstallStep> createState() => _HermesInstallStepState();
}

class _HermesInstallStepState extends State<HermesInstallStep> {
  _Phase _phase = _Phase.checking;
  HermesInspection? _inspection;
  HermesReadinessReport? _report;
  HermesCancelToken? _cancel;
  HermesStepId? _current;

  HermesInstaller? get _installer =>
      widget.installer ?? context.read<SetupWizardService>().hermesInstaller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _inspect());
  }

  @override
  void dispose() {
    _cancel?.cancel();
    super.dispose();
  }

  Future<void> _inspect() async {
    final installer = _installer;
    if (installer == null) {
      return;
    }
    final inspection = await installer.inspect();
    if (!mounted) return;
    setState(() {
      _inspection = inspection;
      _phase = _Phase.ready;
    });
  }

  /// Runs only from the Install button.
  Future<void> _install() async {
    final installer = _installer;
    if (installer == null) {
      return;
    }
    final cancel = HermesCancelToken();
    setState(() {
      _cancel = cancel;
      _phase = _Phase.installing;
      _report = null;
    });
    final report = await installer.install(
      userConfirmed: true,
      cancel: cancel,
      onStep: (step) {
        if (mounted) setState(() => _current = step);
      },
    );
    if (!mounted) return;
    setState(() {
      _report = report;
      _cancel = null;
      _phase = _Phase.done;
    });
    if (report.ready) {
      final after = await installer.inspect();
      if (mounted) setState(() => _inspection = after);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pin = _installer?.pin;
    final product = Brand.current.productName;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.hermesInstallTitle,
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (pin != null)
              Text(
                l10n.hermesInstallIntro(product, pin.version),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            const SizedBox(height: 24),
            ..._body(context, l10n, product),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    AppLocalizations l10n,
    String product,
  ) {
    switch (_phase) {
      case _Phase.checking:
        return <Widget>[
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          Text(l10n.hermesInstallChecking),
        ];
      case _Phase.ready:
        return _readyBody(context, l10n, product);
      case _Phase.installing:
        return <Widget>[
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          Text(l10n.hermesInstallProgress),
          if (_current != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(_stepLabel(l10n, _current!)),
          ],
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _cancel?.cancel,
            child: Text(l10n.commonCancel),
          ),
        ];
      case _Phase.done:
        return _reportBody(context, l10n, _report!);
    }
  }

  List<Widget> _readyBody(
    BuildContext context,
    AppLocalizations l10n,
    String product,
  ) {
    final inspection = _inspection;
    final pin = _installer?.pin;
    if (inspection == null || pin == null) {
      return const <Widget>[];
    }
    if (!inspection.supported) {
      return <Widget>[Text(l10n.hermesInstallUnsupported)];
    }
    final installed = inspection.installedVersion ?? '';
    final String message;
    switch (inspection.relation) {
      case HermesVersionRelation.absent:
        message = l10n.hermesInstallAbsent;
      case HermesVersionRelation.match:
        message = l10n.hermesInstallMatch(installed, product);
      case HermesVersionRelation.olderThanPin:
        message = l10n.hermesInstallOlder(installed, product, pin.version);
      case HermesVersionRelation.newerThanPin:
        message = l10n.hermesInstallNewer(installed, product, pin.version);
      case HermesVersionRelation.unknown:
        message = l10n.hermesInstallUnknown(pin.version);
    }
    return <Widget>[
      Text(message, style: Theme.of(context).textTheme.bodyLarge),
      if (inspection.needsInstall) ...<Widget>[
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _install,
          icon: const Icon(Icons.download),
          label: Text(l10n.hermesInstallButton(pin.version)),
        ),
      ],
    ];
  }

  List<Widget> _reportBody(
    BuildContext context,
    AppLocalizations l10n,
    HermesReadinessReport report,
  ) {
    final colors = AppTheme.colorsOf(context);
    final failure = report.failure;
    return <Widget>[
      for (final step in report.steps.where(
        (step) => step.status != HermesStepStatus.failed,
      ))
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: <Widget>[
              Icon(Icons.check_circle_outline, size: 18, color: colors.success),
              const SizedBox(width: 8),
              Expanded(child: Text(_stepLabel(l10n, step.id))),
            ],
          ),
        ),
      const SizedBox(height: 12),
      if (report.installedVersion != null)
        Text(l10n.hermesReportInstalled(report.installedVersion!)),
      if (report.ready)
        Text(
          report.modelIds.isEmpty
              ? l10n.hermesReportModelNone
              : l10n.hermesReportModels(report.modelIds.join(', ')),
        ),
      const SizedBox(height: 12),
      if (report.ready)
        Text(
          l10n.hermesReportReady(report.pin.version),
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: colors.success, fontWeight: FontWeight.w600),
        )
      else ...<Widget>[
        Text(
          l10n.hermesReportNotReady,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: colors.danger, fontWeight: FontWeight.w600),
        ),
        if (failure != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(_failureMessage(l10n, report, failure)),
          const SizedBox(height: 4),
          Text(
            failure.detail,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textColorLight),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _install,
          icon: const Icon(Icons.refresh),
          label: Text(l10n.commonRetry),
        ),
      ],
    ];
  }

  String _failureMessage(
    AppLocalizations l10n,
    HermesReadinessReport report,
    HermesInstallFailure failure,
  ) {
    final product = Brand.current.productName;
    switch (failure.kind) {
      case HermesInstallFailureKind.notConfirmed:
      case HermesInstallFailureKind.unsupportedPlatform:
        return l10n.hermesFailUnsupported;
      case HermesInstallFailureKind.pythonMissing:
        return l10n.hermesFailPython(
          report.pin.pythonMin,
          report.pin.pythonMaxExclusive,
        );
      case HermesInstallFailureKind.venvFailed:
        return l10n.hermesFailVenv;
      case HermesInstallFailureKind.downloadFailed:
        return l10n.hermesFailDownload;
      case HermesInstallFailureKind.hashMismatch:
        return l10n.hermesFailHash(product);
      case HermesInstallFailureKind.installFailed:
        return l10n.hermesFailInstall;
      case HermesInstallFailureKind.versionMismatch:
        return l10n.hermesFailVersion(report.pin.version);
      case HermesInstallFailureKind.startFailed:
        return l10n.hermesFailStart;
      case HermesInstallFailureKind.healthTimeout:
        return l10n.hermesFailHealth;
      case HermesInstallFailureKind.cancelled:
        return l10n.hermesFailCancelled;
      case HermesInstallFailureKind.budgetExceeded:
        return l10n.hermesFailBudget;
    }
  }

  String _stepLabel(AppLocalizations l10n, HermesStepId id) {
    switch (id) {
      case HermesStepId.python:
        return l10n.hermesStepPython;
      case HermesStepId.venv:
        return l10n.hermesStepVenv;
      case HermesStepId.download:
        return l10n.hermesStepDownload;
      case HermesStepId.verifyHash:
        return l10n.hermesStepVerifyHash;
      case HermesStepId.install:
        return l10n.hermesStepInstall;
      case HermesStepId.verifyVersion:
        return l10n.hermesStepVerifyVersion;
      case HermesStepId.start:
        return l10n.hermesStepStart;
      case HermesStepId.health:
        return l10n.hermesStepHealth;
    }
  }
}
