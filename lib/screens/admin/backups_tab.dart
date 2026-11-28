import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../widgets/admin/backup_status_card.dart';

/// Backups tab for the Admin Center: the read-only backup status card.
class BackupsTab extends StatelessWidget {
  const BackupsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(AppTheme.spacingL),
      child: const BackupStatusCard(),
    );
  }
}
