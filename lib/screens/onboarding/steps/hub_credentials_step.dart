import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../brand/brand_copy.dart';
import '../../../config/theme.dart';
import '../../../di/locator.dart' as di;
import '../../../services/router_server.dart';
import '../../../services/settings_preference_service.dart';
import '../../../services/tailscale_dns_name.dart';

/// Resolves this machine's own Tailscale MagicDNS name. Injectable for tests.
typedef MagicDnsNameLoader = Future<String?> Function();

/// End of the hub role: shows other devices what to enter to join this hub.
///
/// Offers the opt-in "Remote hub access" switch, then surfaces the stable hub
/// token and this computer's MagicDNS name for the joining device (#1490).
class HubCredentialsStep extends StatefulWidget {
  const HubCredentialsStep({
    super.key,
    this.settings,
    this.magicDnsNameLoader,
  });

  final SettingsPreferenceService? settings;
  final MagicDnsNameLoader? magicDnsNameLoader;

  @override
  State<HubCredentialsStep> createState() => _HubCredentialsStepState();
}

class _HubCredentialsStepState extends State<HubCredentialsStep> {
  late final SettingsPreferenceService _settings;
  bool _lanEnabled = false;
  bool _tailscaleEnabled = false;
  String? _token;
  String? _magicDns;

  @override
  void initState() {
    super.initState();
    _settings = widget.settings ??
        (di.serviceLocator.isRegistered<SettingsPreferenceService>()
            ? di.serviceLocator.get<SettingsPreferenceService>()
            : SettingsPreferenceService());
    _load();
  }

  Future<void> _load() async {
    var lan = await _settings.isLanAccessEnabled();
    var tailscale = await _settings.isTailscaleAccessEnabled();
    final legacyEnabled = await _settings.isRemoteHubAccessEnabled();
    // The hub role exists so another device can join; a hub whose remote
    // port was never opened leaves that device with nothing to reach.
    // Default BOTH opt-ins on when no choice has been made yet — the
    // switches below stay the opt-out (#1579).
    final legacyPreference = await _settings.remoteHubAccessPreference();
    if (legacyPreference == null && !lan && !tailscale) {
      await _settings.setLanAccessEnabled(true);
      await _settings.setTailscaleAccessEnabled(true);
      // Keep the legacy flag in sync so existing callers reading the old
      // setting keep working.
      await _settings.setRemoteHubAccessEnabled(true);
      lan = true;
      tailscale = true;
    } else {
      // Existing legacy flag mirrors both opt-ins on; honour that for users
      // who set the old switch.
      lan = lan || legacyEnabled;
      tailscale = tailscale || legacyEnabled;
    }
    var token = await _settings.getRemoteHubToken();
    final anyEnabled = lan || tailscale;
    if (anyEnabled && (token == null || token.isEmpty)) {
      token = await _settings.ensureRemoteHubToken(
        generate: RouterServer.generateAuthSecret,
      );
    }
    String? dns;
    try {
      final loader = widget.magicDnsNameLoader ?? _defaultMagicDns;
      dns = await loader();
    } catch (_) {
      dns = null;
    }
    if (!mounted) return;
    setState(() {
      _lanEnabled = lan;
      _tailscaleEnabled = tailscale;
      _token = token;
      _magicDns = dns;
    });
  }

  Future<String?> _defaultMagicDns() => detectLocalMagicDnsName();

  Future<void> _toggleLan(bool value) async {
    await _settings.setLanAccessEnabled(value);
    if (value) {
      await _settings.ensureRemoteHubToken(
        generate: RouterServer.generateAuthSecret,
      );
    }
    await _load();
  }

  Future<void> _toggleTailscale(bool value) async {
    await _settings.setTailscaleAccessEnabled(value);
    if (value) {
      await _settings.ensureRemoteHubToken(
        generate: RouterServer.generateAuthSecret,
      );
    }
    await _load();
  }

  Future<void> _copyToken() async {
    final token = _token;
    if (token == null || token.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: token));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final anyEnabled = _lanEnabled || _tailscaleEnabled;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            Icons.share,
            size: 48,
            color: Theme.of(context).primaryColor,
          ),
          const SizedBox(height: 16),
          Text(
            BrandCopy.hubCredentialsTitle,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            BrandCopy.hubCredentialsSubtitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppTheme.colorsOf(context).textColorLight,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          SwitchListTile(
            key: const Key('lanAccessToggle'),
            value: _lanEnabled,
            title: const Text('Allow LAN access'),
            subtitle: const Text(
              'Let other devices on this network reach the hub. '
              'Does not expose it on the tailnet.',
            ),
            onChanged: _toggleLan,
          ),
          SwitchListTile(
            key: const Key('tailscaleAccessToggle'),
            value: _tailscaleEnabled,
            title: const Text('Allow Tailscale access'),
            subtitle: const Text(
              'Let paired Tailscale devices reach the hub. '
              'Does not expose it on the LAN.',
            ),
            onChanged: _toggleTailscale,
          ),
          // Backwards-compat: keep the legacy single switch working.
          // Its value mirrors "either opt-in on"; flipping it sets both.
          SwitchListTile(
            key: const Key('hubRemoteAccessToggle'),
            value: anyEnabled,
            title: Text(BrandCopy.remoteHubAccessTitle),
            subtitle: Text(BrandCopy.remoteHubAccessSubtitle),
            onChanged: (value) async {
              await _settings.setRemoteHubAccessEnabled(value);
              await _settings.setLanAccessEnabled(value);
              await _settings.setTailscaleAccessEnabled(value);
              if (value) {
                await _settings.ensureRemoteHubToken(
                  generate: RouterServer.generateAuthSecret,
                );
              }
              await _load();
            },
          ),
          if (anyEnabled) ...[
            const SizedBox(height: 8),
            _CredentialBlock(
              label: BrandCopy.hubCredentialsDnsLabel,
              value: _magicDns,
            ),
            if (_magicDns == null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  BrandCopy.hubCredentialsDnsMissing,
                  key: const Key('hubCredentialsDnsMissing'),
                  style: TextStyle(
                    color: AppTheme.colorsOf(context).textColorLight,
                    height: 1.35,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            _CredentialBlock(
              label: BrandCopy.hubCredentialsTokenLabel,
              value: _token,
              onCopy: _copyToken,
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                BrandCopy.remoteHubAccessNotEnabled,
                style: TextStyle(
                  color: AppTheme.colorsOf(context).textColorLight,
                  height: 1.35,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CredentialBlock extends StatelessWidget {
  const _CredentialBlock({required this.label, this.value, this.onCopy});

  final String label;
  final String? value;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null && value!.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.colorsOf(context).info.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: AppTheme.colorsOf(context).info.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppTheme.colorsOf(context).textColorLight,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  hasValue ? value! : '—',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontFamily: hasValue ? 'monospace' : null,
                      ),
                ),
              ],
            ),
          ),
          if (onCopy != null && hasValue)
            IconButton(
              key: const Key('hubCredentialsCopyToken'),
              icon: const Icon(Icons.copy, size: 18),
              tooltip: BrandCopy.hubCredentialsCopy,
              onPressed: onCopy,
            ),
        ],
      ),
    );
  }
}
