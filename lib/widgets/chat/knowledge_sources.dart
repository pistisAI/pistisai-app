import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/chat_model.dart';
import '../../services/knowledge/knowledge_chat_context.dart';

/// Under an assistant reply: the document passages that were sent with the
/// message (#1178), which `[n]` markers the reply uses, or why no document
/// text was sent. Text only: there is no safe helper to reveal a file.
///
/// Only passages recorded when the turn was sent are listed, so a marker the
/// agent invented is never shown as a source.
class KnowledgeSources extends StatelessWidget {
  const KnowledgeSources({super.key, required this.message});

  final Message message;

  /// The passages recorded on [message], in order.
  static List<KnowledgeSource> sourcesOf(Message message) {
    final raw = message.metadata?['knowledge_sources'];
    if (raw is! List) return const [];
    final out = <KnowledgeSource>[];
    for (final item in raw) {
      if (item is! Map) continue;
      try {
        out.add(KnowledgeSource.fromJson(item));
      } catch (_) {
        // A malformed row is not listed.
      }
    }
    return out;
  }

  static KnowledgeNotice? noticeOf(Message message) {
    final raw = message.metadata?['knowledge_notice'];
    for (final n in KnowledgeNotice.values) {
      if (n.name == raw) return n;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final sources = sourcesOf(message);
    final notice = noticeOf(message);
    if (sources.isEmpty && notice == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final colors = AppTheme.colorsOf(context);

    if (sources.isEmpty) {
      final text = switch (notice!) {
        KnowledgeNotice.cloudConsentOff => l10n.knowledgeNoticeCloudOff,
        KnowledgeNotice.noPassages => l10n.knowledgeNoticeNoPassages,
        KnowledgeNotice.unavailable => l10n.knowledgeNoticeUnavailable,
      };
      return Padding(
        key: const ValueKey<String>('knowledge-notice'),
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.description_outlined, size: 14, color: colors.warning),
            const SizedBox(width: 6),
            Expanded(child: Text(text, style: small)),
          ],
        ),
      );
    }

    final cited = KnowledgeChatContext.citedNumbers(message.content);
    final sent = {for (final s in sources) s.number};
    final unknown = (cited.difference(sent).toList()..sort())
        .map((n) => '[$n]')
        .join(', ');
    return Padding(
      key: const ValueKey<String>('knowledge-sources'),
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.knowledgeSourcesTitle,
            style: small?.copyWith(fontWeight: FontWeight.w600),
          ),
          for (final s in sources)
            Padding(
              key: ValueKey<String>('knowledge-source-${s.number}'),
              padding: const EdgeInsets.only(top: 2),
              child: SelectableText(
                '${s.pageNumber != null ? l10n.knowledgeSourceLineWithPage(s.number, s.fileName, s.pageNumber!) : l10n.knowledgeSourceLine(s.number, s.fileName, s.startOffset, s.endOffset)}'
                ' (${cited.contains(s.number) ? l10n.knowledgeSourceCited : l10n.knowledgeSourceNotCited})',
                style: small,
              ),
            ),
          if (unknown.isNotEmpty)
            Padding(
              key: const ValueKey<String>('knowledge-unknown-markers'),
              padding: const EdgeInsets.only(top: 2),
              child: Text(l10n.knowledgeUnknownMarkers(unknown), style: small),
            ),
        ],
      ),
    );
  }
}
