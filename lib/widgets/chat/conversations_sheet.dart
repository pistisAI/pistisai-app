import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/conversation.dart';
import '../../services/agent_session/conversation_trash.dart';
import '../../services/streaming_chat_service.dart';

/// Opens the conversations sheet: the quiet way to reach other
/// conversations, Trash included (#1186). The chat shows one main
/// conversation by default; this is only shown on request.
Future<void> showConversationsSheet(BuildContext context) {
  final service = context.read<StreamingChatService>();
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) =>
        ChangeNotifierProvider<StreamingChatService>.value(
      value: service,
      child: ConversationsSheet(messenger: messenger),
    ),
  );
}

/// The list of conversations, with rename, Trash, restore and purge.
class ConversationsSheet extends StatelessWidget {
  const ConversationsSheet({super.key, required this.messenger});

  /// Shows results after the sheet is closed.
  final ScaffoldMessengerState messenger;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final service = context.watch<StreamingChatService>();
    final active = service.activeChannels;
    final trashed = service.trashedChannels;
    final currentId = service.currentConversation?.channelId;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.conversationsTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  key: const Key('conversations-new'),
                  onPressed: () async {
                    Navigator.of(context).pop();
                    await service.startNewChannel();
                  },
                  icon: const Icon(Icons.add),
                  label: Text(l10n.conversationsNew),
                ),
              ],
            ),
            for (final conversation in active)
              _ActiveTile(
                conversation: conversation,
                selected: conversation.channelId == currentId,
                messenger: messenger,
              ),
            ExpansionTile(
              key: const Key('conversations-trash'),
              title: Text(l10n.conversationsTrashSection(trashed.length)),
              leading: const Icon(Icons.delete_outline),
              children: [
                if (trashed.isEmpty)
                  ListTile(title: Text(l10n.conversationsTrashEmpty)),
                for (final conversation in trashed)
                  _TrashedTile(
                    conversation: conversation,
                    messenger: messenger,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _subtitle(AppLocalizations l10n, Conversation c) =>
    l10n.channelsMessageCount(c.messages.length);

class _ActiveTile extends StatelessWidget {
  const _ActiveTile({
    required this.conversation,
    required this.selected,
    required this.messenger,
  });

  final Conversation conversation;
  final bool selected;
  final ScaffoldMessengerState messenger;

  bool get _isMain => conversation.channelId == Conversation.pistisaiChannelId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final service = context.read<StreamingChatService>();
    final id = conversation.channelId;
    return ListTile(
      key: Key('conversation-$id'),
      selected: selected,
      leading: Icon(selected ? Icons.chat_bubble : Icons.chat_bubble_outline),
      title: Text(conversation.title,
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        _isMain
            ? '${l10n.conversationsMain} · ${_subtitle(l10n, conversation)}'
            : _subtitle(l10n, conversation),
      ),
      onTap: () async {
        final opened = await service.openChannel(id);
        if (!context.mounted) return;
        if (opened) {
          Navigator.of(context).pop();
        } else {
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.conversationsBusy)),
          );
        }
      },
      trailing: PopupMenuButton<String>(
        key: Key('conversation-menu-$id'),
        onSelected: (value) async {
          if (value == 'rename') {
            final name = await _askName(context, conversation.title);
            if (name != null) await service.renameChannel(id, name);
          } else if (value == 'trash') {
            final outcome = await service.moveToTrash(id);
            if (outcome == TrashOutcome.trashed) {
              messenger.showSnackBar(
                SnackBar(content: Text(l10n.conversationsTrashed)),
              );
            } else {
              messenger.showSnackBar(
                SnackBar(content: Text(l10n.conversationsBusy)),
              );
            }
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'rename',
            child: Text(l10n.conversationsRename),
          ),
          if (!_isMain)
            PopupMenuItem(
              value: 'trash',
              child: Text(l10n.conversationsMoveToTrash),
            ),
        ],
      ),
    );
  }
}

class _TrashedTile extends StatelessWidget {
  const _TrashedTile({required this.conversation, required this.messenger});

  final Conversation conversation;
  final ScaffoldMessengerState messenger;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final service = context.read<StreamingChatService>();
    final id = conversation.channelId;
    return ListTile(
      key: Key('trashed-$id'),
      title: Text(conversation.title,
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(_subtitle(l10n, conversation)),
      trailing: Wrap(
        children: [
          IconButton(
            key: Key('restore-$id'),
            tooltip: l10n.conversationsRestore,
            icon: const Icon(Icons.restore_from_trash),
            onPressed: () async {
              if (await service.restoreFromTrash(id)) {
                messenger.showSnackBar(
                  SnackBar(content: Text(l10n.conversationsRestored)),
                );
              }
            },
          ),
          IconButton(
            key: Key('purge-$id'),
            tooltip: l10n.conversationsPurge,
            icon: const Icon(Icons.delete_forever),
            onPressed: () async {
              final result = await service.purgeConversation(
                id,
                approvalTitle: l10n.conversationsPurgeApprovalTitle,
                approvalSummary: l10n.conversationsPurgeApprovalSummary(
                  conversation.title,
                  conversation.messages.length,
                ),
              );
              messenger.showSnackBar(
                SnackBar(content: Text(_purgeMessage(l10n, result))),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// What to tell the user after a purge, including the runtime copy.
String _purgeMessage(AppLocalizations l10n, PurgeResult result) {
  switch (result.status) {
    case PurgeStatus.purged:
      switch (result.runtimeCopy) {
        case RuntimeCopyOutcome.none:
          return l10n.conversationsPurgedNoRuntime;
        case RuntimeCopyOutcome.ended:
          return l10n.conversationsPurgedRuntimeEnded;
        case RuntimeCopyOutcome.notReached:
          return l10n.conversationsPurgedRuntimeNotReached;
      }
    case PurgeStatus.denied:
      return l10n.conversationsPurgeDenied;
    case PurgeStatus.approvalUnavailable:
      return l10n.conversationsPurgeUnavailable;
    case PurgeStatus.notInTrash:
    case PurgeStatus.notFound:
      return l10n.conversationsPurgeNotInTrash;
  }
}

Future<String?> _askName(BuildContext context, String current) {
  final l10n = AppLocalizations.of(context);
  final controller = TextEditingController(text: current);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.conversationsRenameTitle),
      content: TextField(
        key: const Key('conversation-rename-field'),
        controller: controller,
        autofocus: true,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          key: const Key('conversation-rename-save'),
          onPressed: () =>
              Navigator.of(dialogContext).pop(controller.text.trim()),
          child: Text(l10n.commonSave),
        ),
      ],
    ),
  );
}
