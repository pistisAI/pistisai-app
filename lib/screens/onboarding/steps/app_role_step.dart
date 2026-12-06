import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../brand/brand_copy.dart';
import '../../../config/theme.dart';
import '../../../services/onboarding/setup_wizard_service.dart';
import '../../../services/settings_preference_service.dart';
import '../widgets/connection_method_card.dart';

/// First choice of the wizard: is this computer the hub, or a client of one?
///
/// This runs before any connection attempt so a secondary machine is never
/// asked to install or dial a local Hermes. The selected role lives in the
/// wizard state and is persisted once setup completes.
class AppRoleStep extends StatelessWidget {
  const AppRoleStep({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<SetupWizardService>(
      builder: (context, wizard, child) {
        final selected = wizard.state.role;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.hub_outlined,
                size: 48,
                color: Theme.of(context).primaryColor,
              ),
              const SizedBox(height: 16),
              Text(
                BrandCopy.appRoleTitle,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                BrandCopy.appRoleSubtitle,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTheme.colorsOf(context).textColorLight,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              ConnectionMethodCard(
                key: const Key('wizard-role-hub'),
                icon: Icons.computer,
                title: BrandCopy.appRoleHubTitle,
                description: BrandCopy.appRoleHubDescription,
                selected: selected == AppRole.hub,
                onTap: () => wizard.selectAppRole(AppRole.hub),
              ),
              const SizedBox(height: 16),
              ConnectionMethodCard(
                key: const Key('wizard-role-client'),
                icon: Icons.link,
                title: BrandCopy.appRoleClientTitle,
                description: BrandCopy.appRoleClientDescription,
                selected: selected == AppRole.client,
                onTap: () => wizard.selectAppRole(AppRole.client),
              ),
            ],
          ),
        );
      },
    );
  }
}
