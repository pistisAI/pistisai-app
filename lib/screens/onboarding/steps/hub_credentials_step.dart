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
  bool _enabled = false;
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
    var enabled = await _settings.isRemoteHubAccessEnabled();
    // The hub role exists so another device can join; a hub whose remote port
    // was never opened leaves that device with nothing to reach. Default it on
    // when no choice has been made yet — the switch below stays the opt-out.
    if (await _settings.remoteHubAccessPreference() == null) {
      await _settings.setRemoteHubAccessEnabled(true);
      enabled = true;
    }
    var token = await _settings.getRemoteHubToken();
    if (enabled && (token == null || token.isEmpty)) {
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
      _enabled = enabled;
      _token = token;
      _magicDns = dns;
    });
  }

  Future<String?> _defaultMagicDns() => detectLocalMagicDnsName();

  Future<void> _toggle(bool value) async {
    await _settings.setRemoteHubAccessEnabled(value);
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
            key: const Key('hubRemoteAccessToggle'),
            value: _enabled,
            title: Text(BrandCopy.remoteHubAccessTitle),
            subtitle: Text(BrandCopy.remoteHubAccessSubtitle),
            onChanged: _toggle,
          ),
          if (_enabled) ...[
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
