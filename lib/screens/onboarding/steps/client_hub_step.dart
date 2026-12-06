import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../brand/brand_copy.dart';
import '../../../config/theme.dart';
import '../../../di/locator.dart' as di;
import '../../../services/onboarding/mobile_connection_service.dart';
import '../../../services/onboarding/setup_wizard_service.dart';

/// Desktop equivalent of the phone's hub-connection screen (#1490).
///
/// A client machine has no local Hermes: it asks for the hub's Tailscale
/// MagicDNS name and hub token, then pairs through the same
/// [MobileConnectionService] path the phone uses. It never dials loopback.
class ClientHubStep extends StatefulWidget {
  const ClientHubStep({super.key});

  @override
  State<ClientHubStep> createState() => _ClientHubStepState();
}

class _ClientHubStepState extends State<ClientHubStep> {
  final TextEditingController _hostController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();
  bool _connecting = false;
  String? _error;

  @override
  void dispose() {
    _hostController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  MobileConnectionService _connection() {
    if (di.serviceLocator.isRegistered<MobileConnectionService>()) {
      return di.serviceLocator.get<MobileConnectionService>();
    }
    return MobileConnectionService();
  }

  Future<void> _connect(SetupWizardService wizard) async {
    final connection = _connection();
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      final result = await connection.connectViaTailscaleHub(
        _hostController.text,
        hubToken: _tokenController.text,
      );
      if (!mounted) return;
      if (!result.success) {
        setState(() => _error = result.message);
        return;
      }
      wizard.markClientHubConnected();
      wizard.nextStep();
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SetupWizardService>(
      builder: (context, wizard, child) {
        final connected = wizard.state.clientHubConnected;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.link,
                size: 48,
                color: Theme.of(context).primaryColor,
              ),
              const SizedBox(height: 16),
              Text(
                BrandCopy.appRoleClientTitle,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                BrandCopy.appRoleClientDescription,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTheme.colorsOf(context).textColorLight,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              TextField(
                key: const Key('client-hub-host'),
                controller: _hostController,
                autocorrect: false,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: BrandCopy.clientHubHostLabel,
                  hintText: 'pc-name.tailnet.ts.net',
                  helperText: BrandCopy.clientHubHostHelper,
                  helperMaxLines: 3,
                  prefixIcon: const Icon(Icons.dns_outlined),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('client-hub-token'),
                controller: _tokenController,
                autocorrect: false,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: BrandCopy.clientHubTokenLabel,
                  helperText: BrandCopy.clientHubTokenHelper,
                  helperMaxLines: 3,
                  prefixIcon: const Icon(Icons.vpn_key),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              if (connected)
                Text(
                  BrandCopy.clientHubConnected,
                  style: TextStyle(color: AppTheme.colorsOf(context).success),
                  textAlign: TextAlign.center,
                )
              else
                FilledButton.icon(
                  key: const Key('client-hub-connect'),
                  onPressed: _connecting ? null : () => _connect(wizard),
                  icon: _connecting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.hub),
                  label: Text(BrandCopy.clientHubConnect),
                ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
