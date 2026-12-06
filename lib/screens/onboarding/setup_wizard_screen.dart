import 'dart:async';

import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../config/theme.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/utils/logger.dart';
import 'package:pistisai/screens/onboarding/steps/welcome_step.dart';
import 'package:pistisai/services/hardware/hardware_capability_service.dart';
import 'package:pistisai/di/locator.dart' show serviceLocator;
import 'package:pistisai/screens/onboarding/steps/tailscale_discovery_step.dart';
import 'package:pistisai/screens/onboarding/steps/hermes_location_step.dart';
import 'package:pistisai/screens/onboarding/steps/hermes_install_step.dart';
import 'package:pistisai/screens/onboarding/steps/hermes_url_step.dart';
import 'package:pistisai/screens/onboarding/steps/connection_test_step.dart';
import 'package:pistisai/screens/onboarding/steps/hermes_bot_step.dart';
import 'package:pistisai/screens/onboarding/steps/access_profile_step.dart';
import 'package:pistisai/screens/onboarding/steps/completion_step.dart';
import 'package:pistisai/screens/onboarding/steps/app_role_step.dart';
import 'package:pistisai/screens/onboarding/steps/client_hub_step.dart';
import 'package:pistisai/screens/onboarding/steps/hub_credentials_step.dart';
import 'package:pistisai/services/settings_preference_service.dart';

/// Setup Wizard Screen
/// Guides new users through Hermes Agent setup
class SetupWizardScreen extends StatefulWidget {
  const SetupWizardScreen({super.key});

  @override
  State<SetupWizardScreen> createState() => _SetupWizardScreenState();
}

class _SetupWizardScreenState extends State<SetupWizardScreen> {
  final PageController _pageController = PageController();
  int _lastStep = 0;
  ConnectionMethod? _lastMethod;
  HermesLocation? _lastHermesLocation;
  AppRole? _lastRole;
  String? _lastErrorSnackbarMessage;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  bool _stepListChanged(
      ConnectionMethod? method, HermesLocation? hermesLocation, AppRole role) {
    return _lastMethod != method ||
        _lastHermesLocation != hermesLocation ||
        _lastRole != role;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SetupWizardService>(
      builder: (context, wizard, child) {
        final method = wizard.state.selectedMethod;
        final hermesLocation = wizard.state.hermesLocation;
        final role = wizard.state.role;
        final totalSteps = wizard.totalSteps;
        final currentStep = wizard.state.currentStep;

        if (_stepListChanged(method, hermesLocation, role)) {
          _lastMethod = method;
          _lastHermesLocation = hermesLocation;
          _lastRole = role;
          _lastStep = currentStep;
          // Don't animate on method change, just jump to current step
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_pageController.hasClients && currentStep < totalSteps) {
              _pageController.jumpToPage(currentStep);
            }
          });
        }
        // Listen for step changes and animate page
        else if (currentStep != _lastStep) {
          _lastStep = currentStep;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_pageController.hasClients && currentStep < totalSteps) {
              _pageController.animateToPage(
                currentStep,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
              );
            }
          });
        }

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                _buildProgressIndicator(currentStep, totalSteps),
                Expanded(
                  child: PageView(
                    key: ValueKey(
                        'pageview_${method}_${hermesLocation}_${role}'),
                    controller: _pageController,
                    physics: const NeverScrollableScrollPhysics(),
                    onPageChanged: (index) {
                      wizard.goToStep(index);
                    },
                    children: _buildSteps(wizard.stepKinds),
                  ),
                ),
                if (wizard.state.errorMessage != null &&
                    !wizard.isHermesConnectionTestStep)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                      wizard.state.errorMessage!,
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                _buildNavigationButtons(wizard, totalSteps),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Side padding of the wizard chrome; tighter on narrow windows.
  double get _edgePadding => MediaQuery.sizeOf(context).width < 600 ? 16 : 24;

  Widget _buildProgressIndicator(int currentStep, int totalSteps) {
    return Container(
      padding: EdgeInsets.fromLTRB(_edgePadding, 16, _edgePadding, 12),
      child: Column(
        children: [
          Row(
            children: List.generate(
              totalSteps,
              (index) => Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(
                    right: index < totalSteps - 1 ? 8 : 0,
                  ),
                  decoration: BoxDecoration(
                    color: index <= currentStep
                        ? Theme.of(context).primaryColor
                        : AppTheme.colorsOf(context).textColorLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            AppLocalizations.of(context)
                .wizardStepOf(currentStep + 1, totalSteps),
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }

  /// Pages come from the service's step list, the single source of truth for
  /// both the pages and the "Step X of Y" counter. The exhaustive switch makes
  /// a new [WizardStepKind] without a page a compile error.
  List<Widget> _buildSteps(List<WizardStepKind> kinds) {
    return [
      for (final kind in kinds)
        switch (kind) {
          WizardStepKind.welcome => WelcomeStep(
              capabilityService:
                  serviceLocator.isRegistered<HardwareCapabilityService>()
                      ? serviceLocator.get<HardwareCapabilityService>()
                      : null,
            ),
          WizardStepKind.role => const AppRoleStep(),
          WizardStepKind.clientHub => const ClientHubStep(),
          WizardStepKind.hubCredentials => const HubCredentialsStep(),
          WizardStepKind.location => const HermesLocationStep(),
          WizardStepKind.hermesInstall => const HermesInstallStep(),
          WizardStepKind.tailscaleDiscovery => const TailscaleDiscoveryStep(),
          WizardStepKind.hermesUrl => const HermesUrlStep(),
          WizardStepKind.connectionTest => const ConnectionTestStep(),
          WizardStepKind.hermesBot => const HermesBotStep(),
          WizardStepKind.accessProfile => const AccessProfileStep(),
          WizardStepKind.completion => const CompletionStep(),
        },
    ];
  }

  void _showCompletionError(String message) {
    if (!mounted) return;

    if (_lastErrorSnackbarMessage == message) {
      return;
    }

    _lastErrorSnackbarMessage = message;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.colorsOf(context).danger,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  Widget _buildNavigationButtons(SetupWizardService wizard, int totalSteps) {
    final currentStep = wizard.state.currentStep;
    final isFirstStep = currentStep == 0;
    final isLastStep = currentStep == totalSteps - 1;

    return Container(
      padding: EdgeInsets.fromLTRB(_edgePadding, 12, _edgePadding, 16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: Theme.of(context).dividerColor,
          ),
        ),
      ),
      child: Row(
        children: [
          if (isFirstStep)
            TextButton(
              key: const Key('wizard-set-up-later'),
              onPressed: wizard.state.isLoading
                  ? null
                  : () async {
                      await wizard.deferSetup();
                      if (mounted) {
                        context.go('/chat');
                      }
                    },
              child: Text(AppLocalizations.of(context).wizardSetUpLater),
            )
          else
            Expanded(
              child: OutlinedButton(
                key: const Key('wizard-back'),
                onPressed: () {
                  wizard.previousStep();
                },
                child: Text(AppLocalizations.of(context).commonBack),
              ),
            ),
          if (!isFirstStep) const SizedBox(width: 16),
          Expanded(
            child: FilledButton(
              key: const Key('wizard-next'),
              onPressed: wizard.state.isLoading
                  ? null
                  : () async {
                      if (isLastStep) {
                        final l10n = AppLocalizations.of(context);
                        _lastErrorSnackbarMessage = null;
                        final success = await wizard.completeSetup();

                        if (!success) {
                          final message = wizard.state.errorMessage ??
                              l10n.wizardCompletionFailed;
                          _showCompletionError(message);
                          appLogger.warning(
                            '[SetupWizard] Setup completion failed at final step: $message',
                          );
                          return;
                        }

                        _lastErrorSnackbarMessage = null;
                        _applyHermesToLiveConnection(wizard);

                        // Leave the wizard immediately after marking setup
                        // done. Local Hermes used to stay on this same
                        // CompletionStep for a second "Continue" click.
                        if (mounted) {
                          context.go('/chat');
                        }
                        return;
                      }

                      wizard.nextStep();
                    },
              child: Text(
                isLastStep
                    ? AppLocalizations.of(context).wizardComplete
                    : wizard.state.isLoading
                        ? AppLocalizations.of(context).wizardLoading
                        : AppLocalizations.of(context).wizardNext,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The connection manager built its Hermes client at start, before this
  /// wizard saved the URL and key. Give it the saved values now: a client
  /// without the key is refused (HTTP 401) when chat opens a session.
  void _applyHermesToLiveConnection(SetupWizardService wizard) {
    // The client role pairs through the hub (MobileConnectionService) and has
    // no local Hermes; do not reconfigure the live connection with empty url.
    if (wizard.isClientRole) return;
    if (wizard.state.selectedMethod != ConnectionMethod.hermes) return;
    if (!serviceLocator.isRegistered<ConnectionManagerService>()) return;
    final connection = serviceLocator<ConnectionManagerService>();
    connection.configureHermesRuntime(
      url: wizard.state.hermesUrl ?? '',
      apiKey: wizard.state.hermesApiKey,
    );
    unawaited(connection.testConnection());
  }
}
