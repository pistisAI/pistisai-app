import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:archive/archive.dart';

import '../../l10n/app_localizations.dart';
import '../../services/logging/rotating_log_service.dart';

/// Debug Settings Screen — Export logs and diagnostics
class DebugSettingsScreen extends StatefulWidget {
  const DebugSettingsScreen({super.key});

  @override
  State<DebugSettingsScreen> createState() => _DebugSettingsScreenState();
}

class _DebugSettingsScreenState extends State<DebugSettingsScreen> {
  bool _isExporting = false;
  String? _exportResult;

  /// Export logs and diagnostics as a zip file
  Future<void> _exportDiagnostics() async {
    setState(() {
      _isExporting = true;
      _exportResult = null;
    });

    try {
      // Collect logs from RotatingLogService
      final logService = RotatingLogService();
      final logFiles = await logService.getLogFiles();

      // Collect app version and system info
      final versionInfo = '''
App Version: ${await _getAppVersion()}
Platform: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}
Architecture: ${Platform.version}
Locale: ${Platform.localeName}
''';

      // Create a temporary directory for our export
      final tempDir = await getTemporaryDirectory();
      final exportDir = Directory('${tempDir.path}/diagnostics_export');
      if (await exportDir.exists()) {
        await exportDir.delete(recursive: true);
      }
      await exportDir.create(recursive: true);

      // Write version info
      final versionFile = File('${exportDir.path}/version.txt');
      await versionFile.writeAsString(versionInfo);

      // Copy log files
      for (final logFile in logFiles) {
        final fileName = logFile.uri.pathSegments.last;
        final destination = File('${exportDir.path}/$fileName');
        await logFile.copy(destination.path);
      }

      // Create zip archive
      final archive = Archive();
      
      // Add files to archive
      await for (final file in exportDir.list(recursive: true)) {
        if (file is File) {
          final fileName = file.path.replaceFirst('${exportDir.path}/', '');
          final data = await file.readAsBytes();
          archive.addFile(ArchiveFile(fileName, data.length, data));
        }
      }

      final encoder = ZipEncoder();
      final zipData = Uint8List.fromList(encoder.encode(archive) ?? <int>[]);
      
      // Save to documents directory
      final docsDir = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final zipFile = File('${docsDir.path}/pistisai-diagnostics-$timestamp.zip');
      await zipFile.writeAsBytes(zipData);

      if (mounted) {
        setState(() {
          _isExporting = false;
          _exportResult = 'Diagnostics exported to: ${zipFile.path}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isExporting = false;
          _exportResult = 'Export failed: $e';
        });
      }
    } finally {
      // Clean up temp directory
      try {
        final tempDir = await getTemporaryDirectory();
        final exportDir = Directory('${tempDir.path}/diagnostics_export');
        if (await exportDir.exists()) {
          await exportDir.delete(recursive: true);
        }
      } catch (_) {
        // Ignore cleanup errors
      }
    }
  }

  Future<String> _getAppVersion() async {
    // This would typically come from your app config
    // For now, returning a placeholder
    return '1.0.0+dev';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.debugSettings),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    title: Text(l10n.debugExportLogs),
                    subtitle: Text(l10n.debugExportLogsDescription),
                    trailing: _isExporting
                        ? const CircularProgressIndicator()
                        : const Icon(Icons.download),
                    onTap: _isExporting ? null : _exportDiagnostics,
                  ),
                ),
                if (_exportResult != null) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_exportResult!),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}