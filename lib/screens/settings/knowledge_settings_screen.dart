import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../config/theme.dart';
import '../../di/locator.dart';
import '../../l10n/app_localizations.dart';
import '../../services/knowledge/knowledge_base_service.dart';
import '../../services/knowledge/knowledge_embedding_detector.dart';
import '../../services/settings_preference_service.dart';

/// Settings page for the permissioned business knowledge layer (#1178):
/// add or remove the folders that may be indexed, see what is indexed and
/// re-index. Only the chosen folders are read; the index stays on this device.
class KnowledgeSettingsScreen extends StatefulWidget {
  const KnowledgeSettingsScreen({
    super.key,
    this.service,
    this.pickDirectory,
    this.preferences,
  });

  /// Holds the "Use my documents" setting; defaults to the app's settings.
  final SettingsPreferenceService? preferences;

  /// Defaults to the registered [KnowledgeBaseService].
  final KnowledgeBaseService? service;

  /// Opens a folder picker; defaults to `file_selector`. Returns null when
  /// the person cancels.
  final Future<String?> Function()? pickDirectory;

  @override
  State<KnowledgeSettingsScreen> createState() =>
      _KnowledgeSettingsScreenState();
}

class _KnowledgeSettingsScreenState extends State<KnowledgeSettingsScreen> {
  KnowledgeBaseService? _service;
  List<KnowledgeFolderStatus> _folders = const [];
  KnowledgeIndexReport? _lastRun;
  KnowledgeSearchStatus? _searchStatus;
  bool _checkingEmbeddings = false;
  String? _busyFolder; // folder path being indexed, '*' for all
  bool _loaded = false;
  bool _useDocuments = false;
  late final SettingsPreferenceService _preferences =
      widget.preferences ?? SettingsPreferenceService();

  @override
  void initState() {
    super.initState();
    _service = widget.service ??
        (serviceLocator.isRegistered<KnowledgeBaseService>()
            ? serviceLocator.get<KnowledgeBaseService>()
            : null);
    _refresh();
    _loadUseDocuments();
    _recheckEmbeddings();
  }

  /// Looks again for a local embedding model (loopback only) and shows what
  /// search will use.
  Future<void> _recheckEmbeddings() async {
    final service = _service;
    if (service == null || !service.isSupported || _checkingEmbeddings) return;
    setState(() => _checkingEmbeddings = true);
    try {
      await service.refreshEmbeddingSource();
      final status = await service.searchStatus();
      if (mounted) setState(() => _searchStatus = status);
    } finally {
      if (mounted) setState(() => _checkingEmbeddings = false);
    }
  }

  Future<void> _loadUseDocuments() async {
    bool value;
    try {
      value = await _preferences.isUseDocumentsInChatEnabled();
    } catch (_) {
      value = false;
    }
    if (mounted) setState(() => _useDocuments = value);
  }

  Future<void> _setUseDocuments(bool value) async {
    final l10n = AppLocalizations.of(context);
    try {
      await _preferences.setUseDocumentsInChatEnabled(value);
    } catch (_) {
      if (mounted) _toast(l10n.knowledgeUseDocumentsSaveFailed);
      return;
    }
    if (mounted) setState(() => _useDocuments = value);
  }

  bool get _supported => _service?.isSupported ?? false;

  Future<void> _refresh() async {
    final service = _service;
    if (service == null || !service.isSupported) {
      if (mounted) setState(() => _loaded = true);
      return;
    }
    final folders = await service.folderStatuses();
    final status = await service.searchStatus();
    if (!mounted) return;
    setState(() {
      _folders = folders;
      _searchStatus = status;
      _loaded = true;
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<String?> _pick() async {
    final custom = widget.pickDirectory;
    if (custom != null) return custom();
    return file_selector.getDirectoryPath();
  }

  Future<void> _add() async {
    final service = _service;
    if (service == null) return;
    final l10n = AppLocalizations.of(context);
    final path = await _pick();
    if (path == null || !mounted) return;
    final result = await service.addFolder(path);
    if (!mounted) return;
    _toast(switch (result) {
      KnowledgeAddResult.added => l10n.knowledgeAddedFolder,
      KnowledgeAddResult.alreadyPermitted => l10n.knowledgeAlreadyPermitted,
      KnowledgeAddResult.overlaps => l10n.knowledgeOverlaps,
      KnowledgeAddResult.notFound => l10n.knowledgeFolderNotFound,
      KnowledgeAddResult.notAvailable => l10n.knowledgeAddNotAvailable,
    });
    await _refresh();
  }

  Future<void> _remove(String path) async {
    final service = _service;
    if (service == null) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.knowledgeRemoveConfirmTitle),
        content: Text(l10n.knowledgeRemoveConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.knowledgeCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.knowledgeRemoveFolder),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final removed = await service.removeFolder(path);
    if (!mounted) return;
    if (removed) _toast(l10n.knowledgeRemoved);
    await _refresh();
  }

  Future<void> _reindex(String? path) async {
    final service = _service;
    if (service == null || _busyFolder != null) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _busyFolder = path ?? '*');
    try {
      // Pick up an embedding model started since the page opened.
      await service.refreshEmbeddingSource();
      final report = path == null
          ? await service.indexAll()
          : await service.indexFolder(path);
      if (!mounted) return;
      setState(() => _lastRun = report);
    } catch (e) {
      if (mounted) _toast(l10n.knowledgeReindexFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _busyFolder = null);
    }
    await _refresh();
  }

  String _providerName(AppLocalizations l10n, KnowledgeEmbeddingProvider? p) =>
      switch (p) {
        KnowledgeEmbeddingProvider.ollama => 'Ollama',
        KnowledgeEmbeddingProvider.lmStudio => 'LM Studio',
        null => l10n.knowledgeEmbeddingLocalServer,
      };

  /// Says which search is in use: keywords only, local embeddings, or a model
  /// found whose vectors do not cover every passage yet.
  String _searchModeText(AppLocalizations l10n) {
    final st = _searchStatus;
    final model = st?.model;
    if (st == null || model == null) return l10n.knowledgeSearchKeyword;
    final provider = _providerName(l10n, st.provider);
    if (st.mode == KnowledgeSearchMode.semantic) {
      return l10n.knowledgeSearchSemantic(provider, model);
    }
    return l10n.knowledgeSearchPartial(
        provider, model, st.embeddedChunks, st.totalChunks);
  }

  String _fileName(String path) =>
      path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).last;

  String _when(BuildContext context, DateTime t) {
    final m = MaterialLocalizations.of(context);
    final local = t.toLocal();
    return '${m.formatShortDate(local)} '
        '${m.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final spacing = AppTheme.spacingOf(context);
    final service = _service;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.knowledgeTitle),
        leading: BackButton(onPressed: () => context.go('/config')),
      ),
      body: ListView(
        padding: EdgeInsets.all(spacing.l),
        children: [
          Text(l10n.knowledgeIntro),
          const SizedBox(height: 12),
          if (!_supported && _loaded)
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(l10n.knowledgeUnsupported),
              ),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busyFolder == null ? _add : null,
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: Text(l10n.knowledgeAddFolder),
                ),
                OutlinedButton.icon(
                  onPressed: _busyFolder == null && _folders.isNotEmpty
                      ? () => _reindex(null)
                      : null,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.knowledgeReindexAll),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_busyFolder != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Text(l10n.knowledgeReindexing),
                  ],
                ),
              ),
            if (_loaded && _folders.isEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.folder_off_outlined),
                  title: Text(l10n.knowledgeNoFolders),
                ),
              ),
            for (final f in _folders)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.folder_outlined),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              f.path,
                              style: theme.textTheme.titleSmall,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${l10n.knowledgeFolderFiles(f.fileCount)}, '
                          '${l10n.knowledgeFolderChunks(f.chunkCount)}'),
                      Text(
                        f.lastIndexedAt == null
                            ? l10n.knowledgeNeverIndexed
                            : l10n.knowledgeLastIndexed(
                                _when(context, f.lastIndexedAt!)),
                        style: theme.textTheme.bodySmall,
                      ),
                      if (f.noTextLayerFiles.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          l10n.knowledgeFolderNoTextLayer(
                              f.noTextLayerFiles.length),
                          style: theme.textTheme.bodySmall,
                        ),
                        for (final p in f.noTextLayerFiles.take(10))
                          Text(
                            l10n.knowledgeFileNoTextLayer(_fileName(p)),
                            style: theme.textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: _busyFolder == null
                                ? () => _reindex(f.path)
                                : null,
                            child: Text(l10n.knowledgeReindexFolder),
                          ),
                          TextButton(
                            onPressed: _busyFolder == null
                                ? () => _remove(f.path)
                                : null,
                            child: Text(l10n.knowledgeRemoveFolder),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (_lastRun != null) ...[
              const SizedBox(height: 8),
              Text(l10n.knowledgeLastRun(
                _lastRun!.indexed,
                _lastRun!.skippedUnchanged,
                _lastRun!.removed,
                _lastRun!.skippedTooLarge +
                    _lastRun!.skippedOutsideFolder +
                    _lastRun!.skippedOverLimit +
                    _lastRun!.skippedNoTextLayer +
                    _lastRun!.skippedUnreadable,
              )),
              if (_lastRun!.skippedUnreadable > 0)
                Text(l10n.knowledgeLastRunUnreadable(
                    _lastRun!.skippedUnreadable)),
            ],
            const SizedBox(height: 16),
            if (service != null) Text(_searchModeText(l10n)),
            const SizedBox(height: 4),
            Text(l10n.knowledgeEmbeddingNote, style: theme.textTheme.bodySmall),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _checkingEmbeddings || _busyFolder != null
                    ? null
                    : _recheckEmbeddings,
                child: Text(l10n.knowledgeEmbeddingRecheck),
              ),
            ),
            const SizedBox(height: 8),
            Text(l10n.knowledgeLimits, style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(l10n.knowledgePdfNote, style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.knowledgeUseDocumentsTitle),
              subtitle: Text(l10n.knowledgeUseDocumentsSubtitle),
              value: _useDocuments,
              onChanged: _setUseDocuments,
            ),
            Text(l10n.knowledgeUseDocumentsCloudNote,
                style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}
