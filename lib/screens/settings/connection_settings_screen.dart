import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../brand/brand_copy.dart';
import '../../config/theme.dart';
import '../../di/locator.dart' as di;
import '../../l10n/app_localizations.dart';
import '../../widgets/navigation/breadcrumb_bar.dart';
import '../../services/onboarding/setup_wizard_service.dart';
import '../../services/settings_preference_service.dart';

/// Connection Settings Screen - Network and tunnel configuration
class ConnectionSettingsScreen extends StatefulWidget {
  const ConnectionSettingsScreen({super.key});

  @override
  State<ConnectionSettingsScreen> createState() =>
      _ConnectionSettingsScreenState();
}

class _ConnectionSettingsScreenState extends State<ConnectionSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spacing = AppTheme.spacingOf(context);
    final setupWizardService = context.read<SetupWizardService>();
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.connectionSettingsTitle),
        elevation: 0,
        leading: BackButton(
          onPressed: () {
            context.go('/config');
          },
        ),
      ),
      body: Column(
        children: [
          const AutoBreadcrumbBar(),
          Expanded(
            child: ListView(
              padding: EdgeInsets.all(spacing.l),
              children: [
                Text(l10n.connectionHeading,
                    style: theme.textTheme.headlineMedium),
                const SizedBox(height: 16),
                Text(l10n.connectionDescription),
                const SizedBox(height: 32),

                // Daemon Settings
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.settings_ethernet),
                    title: Text(l10n.connectionDaemonSettings),
                    subtitle: Text(l10n.connectionDaemonSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/settings/daemon'),
                  ),
                ),
                const SizedBox(height: 8),

                // Device Mesh
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.devices),
                    title: Text(l10n.meshTitle),
                    subtitle: Text(l10n.connectionDeviceMeshSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/settings/device-mesh'),
                  ),
                ),
                const SizedBox(height: 8),

                // Connection Status
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.link),
                    title: Text(l10n.connectionStatusTitle),
                    subtitle: Text(l10n.connectionStatusSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/settings/connection-status'),
                  ),
                ),
                const SizedBox(height: 8),

                // Hub / client role (#1490): visible and changeable.
                const _AppRoleCard(),
                const SizedBox(height: 8),

                // Remote hub access (#861): opt-in, token-protected, honest.
                // Two independent switches (#1579): enabling LAN does not
                // expose the router on the tailnet, and vice versa.
                const _RemoteHubAccessCard(),
                const SizedBox(height: 8),

                // Re-run Setup Wizard
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.restart_alt),
                    title: Text(l10n.connectionRerunWizard),
                    subtitle: Text(l10n.connectionRerunWizardSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      // Confirm before clearing setup
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(l10n.connectionRerunWizard),
                          content: Text(l10n.connectionRerunWizardBody),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(false),
                              child: Text(l10n.commonCancel),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(context).pop(true),
                              style: FilledButton.styleFrom(
                                backgroundColor:
                                    AppTheme.colorsOf(context).warning,
                              ),
                              child: Text(l10n.connectionClearAndRerun),
                            ),
                          ],
                        ),
                      );

                      if (confirmed != true || !mounted) return;
                      try {
                        // Clears the deferred flag, the stored completion
                        // record and the step state, then re-checks that the
                        // wizard is really due before navigating to it.
                        final wizardDue = await setupWizardService.restart();
                        if (!context.mounted) return;
                        if (!wizardDue) {
                          throw StateError('setup wizard is still marked done');
                        }
                        context.go('/setup');
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(l10n.connectionClearFailed('$e')),
                            backgroundColor: AppTheme.colorsOf(context).danger,
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Opt-in switches for LAN and Tailscale access to the embedded desktop hub.
///
/// Two independent switches (#1579). Enabling LAN does **not** expose the
/// router on the tailnet, and enabling Tailscale does **not** expose it on
/// the LAN. The router binds at service setup, so the setting is applied on
/// the next start. The token is generated then and shown here for the phone.
class _RemoteHubAccessCard extends StatefulWidget {
  const _RemoteHubAccessCard();

  @override
  State<_RemoteHubAccessCard> createState() => _RemoteHubAccessCardState();
}

class _RemoteHubAccessCardState extends State<_RemoteHubAccessCard> {
  late final SettingsPreferenceService _settings;
  bool _lanEnabled = false;
  bool _tailscaleEnabled = false;
  String? _token;

  @override
  void initState() {
    super.initState();
    _settings = di.serviceLocator.isRegistered<SettingsPreferenceService>()
        ? di.serviceLocator.get<SettingsPreferenceService>()
        : SettingsPreferenceService();
    _load();
  }

  Future<void> _load() async {
    // Mirror the legacy "remote hub access" flag onto both opt-ins so a
    // user who enabled the old switch keeps working until they explicitly
    // choose the new ones. The legacy setter writes both, the legacy getter
    // reads either (#1579).
    final lan = await _settings.isLanAccessEnabled();
    final tailscale = await _settings.isTailscaleAccessEnabled();
    final legacy = await _settings.isRemoteHubAccessEnabled();
    final token = await _settings.getRemoteHubToken();
    if (!mounted) return;
    setState(() {
      _lanEnabled = lan || legacy;
      _tailscaleEnabled = tailscale || legacy;
      _token = token;
    });
  }

  Future<void> _toggleLan(bool value) async {
    await _settings.setLanAccessEnabled(value);
    // Keep the legacy flag in sync so existing callers reading it keep
    // working. The single legacy switch mirrors either opt-in being on.
    if (value) await _settings.setRemoteHubAccessEnabled(true);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content:
              Text(AppLocalizations.of(context).connectionRemoteHubRestart)),
    );
  }

  Future<void> _toggleTailscale(bool value) async {
    await _settings.setTailscaleAccessEnabled(value);
    if (value) await _settings.setRemoteHubAccessEnabled(true);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content:
              Text(AppLocalizations.of(context).connectionRemoteHubRestart)),
    );
  }

  Future<void> _copyToken(String token) async {
    await Clipboard.setData(ClipboardData(text: token));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content:
              Text(AppLocalizations.of(context).connectionRemoteHubCopied)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final anyEnabled = _lanEnabled || _tailscaleEnabled;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: const Key('lanAccessToggle'),
              value: _lanEnabled,
              title: const Text('Allow LAN access'),
              subtitle: const Text(
                'Let other devices on this network reach the agent. '
                'Does not expose it on the tailnet.',
              ),
              onChanged: _toggleLan,
            ),
            SwitchListTile(
              key: const Key('tailscaleAccessToggle'),
              value: _tailscaleEnabled,
              title: const Text('Allow Tailscale access'),
              subtitle: const Text(
                'Let paired Tailscale devices reach the agent. '
                'Does not expose it on the LAN.',
              ),
              onChanged: _toggleTailscale,
            ),
            // Backwards-compat: keep the legacy single-switch widget so
            // existing tests (and any external automation) still find the
            // same key. The value mirrors "either opt-in on" and writes
            // both flags when flipped.
            SwitchListTile(
              key: const Key('remoteHubAccessToggle'),
              value: anyEnabled,
              title: Text(l10n.connectionRemoteHubTitle),
              subtitle: Text(l10n.connectionRemoteHubSubtitle),
              onChanged: (value) async {
                // Setting either side keeps the legacy flag in sync. The
                // simpler mapping: turn LAN on (covers the common phone-on-
                // wifi case the legacy switch was used for).
                await _toggleLan(value);
                await _toggleTailscale(value);
              },
            ),
            if (anyEnabled) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _token == null || _token!.isEmpty
                    ? Text(l10n.connectionRemoteHubTokenPending)
                    : Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              _token!,
                              key: const Key('remoteHubAccessToken'),
                            ),
                          ),
                          IconButton(
                            key: const Key('remoteHubAccessCopy'),
                            icon: const Icon(Icons.copy),
                            tooltip: l10n.connectionRemoteHubCopy,
                            onPressed: () => _copyToken(_token!),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

/// Hub/client role picker (#1490). Persisted in prefs; startup dials the
/// endpoint the chosen role implies (loopback Hermes for the hub, a remote
/// hub for the client).
class _AppRoleCard extends StatefulWidget {
  const _AppRoleCard();

  @override
  State<_AppRoleCard> createState() => _AppRoleCardState();
}

class _AppRoleCardState extends State<_AppRoleCard> {
  late final SettingsPreferenceService _settings;
  AppRole _role = AppRole.hub;

  @override
  void initState() {
    super.initState();
    _settings = di.serviceLocator.isRegistered<SettingsPreferenceService>()
        ? di.serviceLocator.get<SettingsPreferenceService>()
        : SettingsPreferenceService();
    _load();
  }

  Future<void> _load() async {
    final role = await _settings.getAppRole() ?? AppRole.hub;
    if (!mounted) return;
    setState(() => _role = role);
  }

  Future<void> _select(AppRole role) async {
    await _settings.setAppRole(role);
    if (!mounted) return;
    setState(() => _role = role);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    BrandCopy.appRoleSettingsTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    BrandCopy.appRoleSettingsSubtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTheme.colorsOf(context).textColorLight,
                        ),
                  ),
                ],
              ),
            ),
            RadioListTile<AppRole>(
              key: const Key('appRoleHub'),
              title: Text(BrandCopy.appRoleHubTitle),
              subtitle: Text(BrandCopy.appRoleHubDescription),
              value: AppRole.hub,
              groupValue: _role,
              onChanged: (value) {
                if (value != null) _select(value);
              },
            ),
            RadioListTile<AppRole>(
              key: const Key('appRoleClient'),
              title: Text(BrandCopy.appRoleClientTitle),
              subtitle: Text(BrandCopy.appRoleClientDescription),
              value: AppRole.client,
              groupValue: _role,
              onChanged: (value) {
                if (value != null) _select(value);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
