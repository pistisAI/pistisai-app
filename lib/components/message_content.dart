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
        // One status row for thinking and tool-running, same height in both.
        // Shown only until the first content token: once text streams in the
        // bubble grows by more than the row, so dropping it is not a jump.
        if (!hasContent && (message.isStreaming || isAgentRunning))
          _buildStatusSlot(context, toolCalls),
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

  /// Mounts the tool-call surface: one fixed-height summary row that expands
  /// into the existing per-call cards on tap (#1559). The row is collapsed by
  /// default so the chat does not paint every tool as its own bordered card.
  Widget _buildToolCalls(
      BuildContext context, List<Map<String, dynamic>> toolCalls) {
    return _ToolCallsSection(toolCalls: toolCalls);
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
  // Status row (thinking / tool running)
  // ---------------------------------------------------------------------------

  /// Fixed height of the status row. Thinking and tool-running share it so the
  /// bubble never resizes when the label swaps.
  static const double statusRowHeight = 24;

  /// Name of the tool still running, from the `tool_calls` metadata that
  /// StreamingChatService writes, or null when none is active.
  String? _runningToolName(List<Map<String, dynamic>> toolCalls) {
    for (final tc in toolCalls.reversed) {
      if (tc['isCompleted'] == true) continue;
      final name = tc['name'];
      if (name is String && name.isNotEmpty) return name;
    }
    return null;
  }

  Widget _buildStatusSlot(
    BuildContext context,
    List<Map<String, dynamic>> toolCalls,
  ) {
    final colors = AppTheme.colorsOf(context);
    final label =
        _runningToolName(toolCalls) ??
        AppLocalizations.of(context).chatThinking;
    return SizedBox(
      key: const ValueKey<String>('message-status-row'),
      height: statusRowHeight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
            ),
          ),
          SizedBox(width: AppTheme.spacingS),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.textColorLight,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders one tool-call card with state colour, name, preview and trailing
/// icon. Reused by [_ToolCallsSection] when expanded.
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

/// Owns the collapsed/expanded state for the assistant bubble's tool-call
/// surface (#1559). While collapsed it renders one fixed-height summary row;
/// when expanded it appends the per-call [_buildToolCallCard] widgets.
class _ToolCallsSection extends StatefulWidget {
  final List<Map<String, dynamic>> toolCalls;

  const _ToolCallsSection({required this.toolCalls});

  @override
  State<_ToolCallsSection> createState() => _ToolCallsSectionState();
}

class _ToolCallsSectionState extends State<_ToolCallsSection> {
  bool _expanded = false;

  void _toggle() => setState(() => _expanded = !_expanded);

  @override
  Widget build(BuildContext context) {
    if (_expanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ToolCallsSummaryRow(
            toolCalls: widget.toolCalls,
            expanded: true,
            onToggle: _toggle,
          ),
          const SizedBox(height: 4),
          ...widget.toolCalls.map((tc) => _buildToolCallCard(context, tc)),
          const SizedBox(height: 8),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: _ToolCallsSummaryRow(
        toolCalls: widget.toolCalls,
        expanded: false,
        onToggle: _toggle,
      ),
    );
  }
}

/// Single-row summary for the tool-call surface. Matches the height and
/// layout shape of the streaming status row so the bubble cannot jump
/// (#1547, #1548). Tapping the row toggles expand/collapse.
class _ToolCallsSummaryRow extends StatelessWidget {
  final List<Map<String, dynamic>> toolCalls;
  final bool expanded;
  final VoidCallback onToggle;

  const _ToolCallsSummaryRow({
    required this.toolCalls,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final l10n = AppLocalizations.of(context);

    var errorCount = 0;
    Map<String, dynamic>? running;
    for (final tc in toolCalls.reversed) {
      if (tc['isCompleted'] == true) continue;
      final name = tc['name'];
      if (name is String && name.isNotEmpty) {
        running = tc;
        break;
      }
    }
    for (final tc in toolCalls) {
      if (tc['isError'] == true) errorCount++;
    }
    final hasError = errorCount > 0;
    final iconColor = hasError ? colors.danger : colors.textColorLight;
    final labelStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: iconColor,
          fontStyle: FontStyle.italic,
        );

    final Widget label;
    if (running != null) {
      final name = (running['name'] as String?) ?? '';
      label = Text(
        l10n.toolCallsRunning(name),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: labelStyle,
      );
    } else if (hasError) {
      label = Text(
        '${l10n.toolCallsCount(toolCalls.length)} '
        '${l10n.toolCallsFailures(errorCount)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: labelStyle,
      );
    } else {
      label = Text(
        l10n.toolCallsCount(toolCalls.length),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: labelStyle,
      );
    }

    return SizedBox(
      key: const ValueKey<String>('message-tool-calls-row'),
      height: MessageContent.statusRowHeight,
      width: double.infinity,
      child: InkWell(
        onTap: onToggle,
        child: Row(
          children: [
            Icon(Icons.handyman_outlined, size: 16, color: iconColor),
            const SizedBox(width: AppTheme.spacingS),
            Flexible(child: label),
            const SizedBox(width: AppTheme.spacingS),
            Icon(
              expanded ? Icons.expand_less : Icons.expand_more,
              size: 18,
              color: iconColor,
            ),
          ],
        ),
      ),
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
