import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../widgets/admin/backup_status_card.dart';
import '../../widgets/admin/machine_info_card.dart';

/// IT tab for the Admin Center: the read-only backup status card and the
/// "This machine" card (#1122).
class BackupsTab extends StatelessWidget {
  const BackupsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(AppTheme.spacingL),
      child: Column(
        children: [
          const BackupStatusCard(),
          SizedBox(height: AppTheme.spacingM),
          const MachineInfoCard(),
        ],
      ),
    );
  }
}
