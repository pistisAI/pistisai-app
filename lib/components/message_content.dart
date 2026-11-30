import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'dart:convert';
import '../config/theme.dart';
import 'code_block.dart';
import '../l10n/app_localizations.dart';
import '../models/chat_model.dart';
import '../widgets/approval/tool_approval_cards.dart';
import '../widgets/chat/knowledge_sources.dart';

/// Whether a markdown image URL may be fetched without an explicit user tap.
///
/// Remote hosts are blocked by default so rendering a message cannot leak the
/// user's IP (or URL query params) without consent. `data:` and loopback hosts
/// stay auto-loaded.
bool shouldAutoLoadMarkdownImageUrl(String url) {
  if (url.startsWith('data:')) {
    return true;
  }
  final uri = Uri.tryParse(url);
  if (uri == null) {
    return false;
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    return false;
  }
  final host = uri.host.toLowerCase();
  return host == 'localhost' ||
      host == '127.0.0.1' ||
      host == '::1' ||
      host == '[::1]';
}

class MessageContent extends StatelessWidget {
  final Message message;

  const MessageContent({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final hasContent = message.content.isNotEmpty;
    // message.reasoning is not rendered. Sync already leaves it null.
    final hasMarkdown = _hasMarkdown(message.content);
    final toolCalls = _extractToolCalls();
    final isAgentRunning = message.metadata?['isAgentRunning'] == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Tool calls — show above the response content
        if (toolCalls.isNotEmpty) _buildToolCalls(context, toolCalls),
        // Tool calls paused until the user approves or denies them (#1188)
        if (message.isStreaming) const ToolApprovalCards(),
        // Calls refused without a person pressing Deny (#1188)
        ..._approvalNotices(context),
        // Active agent indicator (tool running but no completed text yet)
        if (isAgentRunning && !hasContent)
          _buildAgentActivityIndicator(context),
        if (hasContent)
          hasMarkdown
              ? _buildMarkdownContent(context, message.content)
              : SelectableText(
                  message.content,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                        height: 1.5,
                      ),
                ),
        // Document passages sent with the turn, or why none were (#1178)
        if (!message.isStreaming) KnowledgeSources(message: message),
        if (message.metadata?['stopped'] == true)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              AppLocalizations.of(context).chatReplyStopped,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.colorsOf(context).textColorLight,
                    fontStyle: FontStyle.italic,
                  ),
            ),
          ),
        if (message.isStreaming && !hasContent && !isAgentRunning)
          _buildTypingIndicator(context),
      ],
    );
  }

  /// Extract tool call metadata from the message.
  List<Map<String, dynamic>> _extractToolCalls() {
    final meta = message.metadata;
    if (meta == null) return [];
    final toolCalls = meta['tool_calls'];
    if (toolCalls is! List) return [];
    return toolCalls.cast<Map<String, dynamic>>();
  }

  List<Widget> _approvalNotices(BuildContext context) {
    final raw = message.metadata?['approval_notices'];
    if (raw is! List) return const <Widget>[];
    final l10n = AppLocalizations.of(context);
    final colors = AppTheme.colorsOf(context);
    final widgets = <Widget>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final tool = item['tool'];
      if (tool is! String || tool.isEmpty) continue;
      final text = switch (item['reason']) {
        'timed_out' => l10n.approvalNoticeTimedOut(tool),
        'not_described' => l10n.approvalNoticeNotDescribed(tool),
        'run_ended' => l10n.approvalNoticeRunEnded(tool),
        _ => null,
      };
      if (text == null) continue;
      widgets.add(Container(
        key: ValueKey<String>('approval-notice-${widgets.length}'),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.warning.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.warning.withValues(alpha: 0.6)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.block, size: 16, color: colors.warning),
            const SizedBox(width: 6),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
        ),
      ));
    }
    return widgets;
  }

  bool _hasMarkdown(String content) {
    return content.contains('```') ||
        content.contains('**') ||
        content.contains('#') ||
        content.contains('[') && content.contains('](') ||
        content.contains('* ') ||
        content.contains('![');
  }

  // ---------------------------------------------------------------------------
  // Tool calls UI
  // ---------------------------------------------------------------------------

  Widget _buildToolCalls(
      BuildContext context, List<Map<String, dynamic>> toolCalls) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        ...toolCalls.map((tc) => _buildToolCallCard(context, tc)),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildToolCallCard(BuildContext context, Map<String, dynamic> tc) {
    final name = tc['name'] as String? ?? 'unknown';
    final preview = tc['preview'] as String?;
    final isCompleted = tc['isCompleted'] as bool? ?? false;
    final isError = tc['isError'] as bool? ?? false;
    final duration = tc['duration'] as double? ?? 0.0;
    final emoji = tc['emoji'] as String? ?? '🔧';

    // Color coding
    Color borderColor;
    Color backgroundColor;
    Widget trailing;

    if (isError) {
      borderColor = AppTheme.colorsOf(context).danger.withValues(alpha: 0.5);
      backgroundColor =
          AppTheme.colorsOf(context).danger.withValues(alpha: 0.05);
      trailing = Icon(Icons.error_outline,
          size: 14, color: AppTheme.colorsOf(context).danger);
    } else if (!isCompleted) {
      // Still running — pulsing indicator
      borderColor = AppTheme.colorsOf(context).primary.withValues(alpha: 0.5);
      backgroundColor =
          AppTheme.colorsOf(context).primary.withValues(alpha: 0.05);
      trailing = SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor:
              AlwaysStoppedAnimation<Color>(AppTheme.colorsOf(context).primary),
        ),
      );
    } else {
      borderColor = AppTheme.colorsOf(context).secondary.withValues(alpha: 0.3);
      backgroundColor =
          AppTheme.colorsOf(context).textColor.withValues(alpha: 0.03);
      trailing = Icon(Icons.check_circle_outline,
          size: 14, color: AppTheme.colorsOf(context).success);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      name,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.colorsOf(context).textColor,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'monospace',
                            fontSize: 11,
                          ),
                    ),
                    if (isCompleted && duration > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '${duration.toStringAsFixed(1)}s',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppTheme.colorsOf(context).textColorLight,
                              fontSize: 10,
                            ),
                      ),
                    ],
                  ],
                ),
                if (preview != null && preview.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.colorsOf(context).textColorLight,
                            fontSize: 11,
                          ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          trailing,
        ],
      ),
    );
  }

  Widget _buildAgentActivityIndicator(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.colorsOf(context).primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: AppTheme.colorsOf(context).primary.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(
                  AppTheme.colorsOf(context).primary),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Agent working...',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppTheme.colorsOf(context).primary,
                  fontStyle: FontStyle.italic,
                ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Markdown content
  // ---------------------------------------------------------------------------

  Widget _buildMarkdownContent(BuildContext context, String content) {
    return MarkdownBody(
      data: content,
      selectable: true,
      styleSheet: MarkdownStyleSheet(
        p: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppTheme.colorsOf(context).textColor,
              height: 1.5,
            ),
        h1: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: AppTheme.colorsOf(context).textColor,
              fontWeight: FontWeight.bold,
            ),
        h2: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppTheme.colorsOf(context).textColor,
              fontWeight: FontWeight.bold,
            ),
        h3: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppTheme.colorsOf(context).textColor,
              fontWeight: FontWeight.bold,
            ),
        code: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              backgroundColor:
                  AppTheme.colorsOf(context).secondary.withValues(alpha: 0.1),
              color: AppTheme.colorsOf(context).primary,
            ),
        codeblockDecoration: BoxDecoration(
          color: AppTheme.colorsOf(context).backgroundCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppTheme.colorsOf(context).secondary.withValues(alpha: 0.3),
          ),
        ),
        blockquote: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppTheme.colorsOf(context).textColorLight,
              fontStyle: FontStyle.italic,
            ),
        blockquoteDecoration: BoxDecoration(
          color: AppTheme.colorsOf(context).secondary.withValues(alpha: 0.1),
          border: Border(
            left: BorderSide(
              color: AppTheme.colorsOf(context).secondary,
              width: 3,
            ),
          ),
        ),
        listBullet: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppTheme.colorsOf(context).textColor,
            ),
        tableHead: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppTheme.colorsOf(context).textColor,
            ),
        tableBody: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppTheme.colorsOf(context).textColor,
            ),
        tableBorder: TableBorder.all(
          color: AppTheme.colorsOf(context).secondary.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      builders: <String, MarkdownElementBuilder>{'pre': CodeBlockBuilder()},
      imageBuilder: (uri, title, alt) {
        return _buildImageWidget(context, uri.toString(), alt);
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Image widgets
  // ---------------------------------------------------------------------------

  Widget _buildImageWidget(BuildContext context, String url, String? alt) {
    if (url.startsWith('data:image')) {
      return _buildBase64Image(context, url, alt);
    }
    return _NetworkMarkdownImage(
      url: url,
      alt: alt,
      autoLoad: shouldAutoLoadMarkdownImageUrl(url),
    );
  }

  Widget _buildBase64Image(BuildContext context, String dataUrl, String? alt) {
    try {
      final base64String = dataUrl.split(',').last;
      final imageBytes = base64Decode(base64String);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(
            imageBytes,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.colorsOf(context)
                      .secondary
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppTheme.colorsOf(context)
                        .secondary
                        .withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  children: [
                    Icon(Icons.broken_image,
                        color: AppTheme.colorsOf(context).textColorLight),
                    const SizedBox(height: 8),
                    Text(
                      'Failed to load base64 image',
                      style: TextStyle(
                          color: AppTheme.colorsOf(context).textColorLight),
                    ),
                    if (alt != null && alt.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        alt,
                        style: TextStyle(
                            color: AppTheme.colorsOf(context).textColorLight),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      );
    } catch (e) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.colorsOf(context).danger.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppTheme.colorsOf(context).danger.withValues(alpha: 0.3),
          ),
        ),
        child: Column(
          children: [
            Icon(Icons.error_outline, color: AppTheme.colorsOf(context).danger),
            const SizedBox(height: 8),
            Text(
              'Invalid base64 image',
              style: TextStyle(color: AppTheme.colorsOf(context).danger),
            ),
          ],
        ),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Typing indicator
  // ---------------------------------------------------------------------------

  Widget _buildTypingIndicator(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(
                AppTheme.colorsOf(context).primary),
          ),
        ),
        SizedBox(width: AppTheme.spacingS),
        Text(
          'Thinking...',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppTheme.colorsOf(context).textColorLight,
                fontStyle: FontStyle.italic,
              ),
        ),
      ],
    );
  }
}

/// Network markdown image: auto-loads only when [autoLoad] is true; otherwise
/// shows a tap-to-load placeholder so remote fetches need consent.
class _NetworkMarkdownImage extends StatefulWidget {
  final String url;
  final String? alt;
  final bool autoLoad;

  const _NetworkMarkdownImage({
    required this.url,
    required this.alt,
    required this.autoLoad,
  });

  @override
  State<_NetworkMarkdownImage> createState() => _NetworkMarkdownImageState();
}

class _NetworkMarkdownImageState extends State<_NetworkMarkdownImage> {
  late bool _loadRequested;

  @override
  void initState() {
    super.initState();
    _loadRequested = widget.autoLoad;
  }

  @override
  Widget build(BuildContext context) {
    if (!_loadRequested) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Material(
          color: AppTheme.colorsOf(context).secondary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _loadRequested = true),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.colorsOf(context)
                      .secondary
                      .withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                children: [
                  Icon(Icons.image_outlined,
                      color: AppTheme.colorsOf(context).textColorLight),
                  const SizedBox(height: 8),
                  Text(
                    'Load image',
                    style:
                        TextStyle(color: AppTheme.colorsOf(context).textColor),
                  ),
                  if (widget.alt != null && widget.alt!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.alt!,
                      style: TextStyle(
                          color: AppTheme.colorsOf(context).textColorLight),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          widget.url,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color:
                    AppTheme.colorsOf(context).secondary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.colorsOf(context)
                      .secondary
                      .withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                children: [
                  Icon(Icons.broken_image,
                      color: AppTheme.colorsOf(context).textColorLight),
                  const SizedBox(height: 8),
                  Text(
                    'Failed to load image',
                    style: TextStyle(
                        color: AppTheme.colorsOf(context).textColorLight),
                  ),
                  if (widget.alt != null && widget.alt!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.alt!,
                      style: TextStyle(
                          color: AppTheme.colorsOf(context).textColorLight),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            );
          },
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Container(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: CircularProgressIndicator(
                  value: loadingProgress.expectedTotalBytes != null
                      ? loadingProgress.cumulativeBytesLoaded /
                          loadingProgress.expectedTotalBytes!
                      : null,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
