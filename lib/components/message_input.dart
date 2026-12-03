import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';

/// Renders the main chat message input area.
class MessageInput extends StatefulWidget {
  final Function(String) onSendMessage;
  final bool isLoading;

  /// Stops the running reply. When set, the stop button replaces the send
  /// button while [isLoading]. The text field stays editable meanwhile, but
  /// nothing is sent until the reply ends or is stopped (no queue).
  final VoidCallback? onStop;

  /// True when stopping really stops the agent in its runtime. Decides the
  /// label: "Stop", or "Stop showing reply" when the runtime keeps working.
  final bool stopCancelsRuntime;
  final String? placeholder;
  final int maxLines;

  const MessageInput({
    super.key,
    required this.onSendMessage,
    this.isLoading = false,
    this.onStop,
    this.stopCancelsRuntime = false,
    this.placeholder,
    this.maxLines = 4,
  });

  @override
  State<MessageInput> createState() => _MessageInputState();
}

class _MessageInputState extends State<MessageInput> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _isEmpty = true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final isEmpty = _controller.text.trim().isEmpty;
    if (isEmpty != _isEmpty) {
      setState(() {
        _isEmpty = isEmpty;
      });
    }
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isNotEmpty && !widget.isLoading) {
      widget.onSendMessage(text);
      _controller.clear();

      // Re-focus the text field after sending
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _focusNode.requestFocus();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: {
        const SingleActivator(LogicalKeyboardKey.enter):
            _SendMessageIntent(this),
        const SingleActivator(LogicalKeyboardKey.numpadEnter):
            _SendMessageIntent(this),
      },
      child: Actions(
        actions: {
          _SendMessageIntent: CallbackAction<_SendMessageIntent>(
            onInvoke: (_) {
              _sendMessage();
              return null;
            },
          ),
        },
        child: Container(
          padding: EdgeInsets.all(AppTheme.spacingM),
          decoration: BoxDecoration(
            color: AppTheme.colorsOf(context).backgroundMain,
            border: Border(
              top: BorderSide(
                color:
                    AppTheme.colorsOf(context).secondary.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
          ),
          child: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Text input
                Expanded(
                  child: Container(
                    constraints: BoxConstraints(
                      maxHeight: widget.maxLines * 24.0 +
                          32, // Approximate line height + padding
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.colorsOf(context).backgroundCard,
                      borderRadius:
                          BorderRadius.circular(AppTheme.borderRadiusM),
                      border: Border.all(
                        color: _focusNode.hasFocus
                            ? AppTheme.colorsOf(context)
                                .primary
                                .withValues(alpha: 0.5)
                            : AppTheme.colorsOf(context)
                                .secondary
                                .withValues(alpha: 0.3),
                        width: 1.5,
                      ),
                    ),
                    child: TextField(
                      key: const Key('message-input-field'),
                      controller: _controller,
                      focusNode: _focusNode,
                      maxLines: null,
                      textInputAction: TextInputAction.send,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppTheme.colorsOf(context).textColor,
                            height: 1.5,
                          ),
                      decoration: InputDecoration(
                        hintText: widget.placeholder ??
                            AppLocalizations.of(context)
                                .messageInputPlaceholder,
                        hintStyle: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(
                              color: AppTheme.colorsOf(context).textColorLight,
                            ),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.all(AppTheme.spacingM),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                      onChanged: (_) => _onTextChanged(),
                    ),
                  ),
                ),

                SizedBox(width: AppTheme.spacingS),

                // Send button
                _buildSendButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStopButton() {
    final l10n = AppLocalizations.of(context);
    final label = widget.stopCancelsRuntime
        ? l10n.chatStopReply
        : l10n.chatStopShowingReply;
    final colors = AppTheme.colorsOf(context);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: SizedBox(
          key: const ValueKey('message-input-stop'),
          width: 48,
          height: 48,
          child: Material(
            color: colors.primary,
            borderRadius: BorderRadius.circular(AppTheme.borderRadiusM),
            child: InkWell(
              onTap: widget.onStop,
              borderRadius: BorderRadius.circular(AppTheme.borderRadiusM),
              child: Center(
                child: Icon(Icons.stop, color: colors.textColor, size: 22),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSendButton() {
    if (widget.isLoading && widget.onStop != null) return _buildStopButton();
    final canSend = !_isEmpty && !widget.isLoading;

    return AnimatedContainer(
      key: const Key('message-input-send'),
      duration: const Duration(milliseconds: 200),
      width: 48,
      height: 48,
      child: Material(
        color: canSend
            ? AppTheme.colorsOf(context).primary
            : AppTheme.colorsOf(context).textColorLight.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(AppTheme.borderRadiusM),
        child: InkWell(
          onTap: canSend ? _sendMessage : null,
          borderRadius: BorderRadius.circular(AppTheme.borderRadiusM),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.borderRadiusM),
              boxShadow: canSend
                  ? [
                      BoxShadow(
                        color: AppTheme.colorsOf(context)
                            .primary
                            .withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Center(
              child: widget.isLoading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          AppTheme.colorsOf(context)
                              .textColor
                              .withValues(alpha: 0.8),
                        ),
                      ),
                    )
                  : Icon(
                      Icons.send,
                      color: canSend
                          ? AppTheme.colorsOf(context).textColor
                          : AppTheme.colorsOf(context).textColorLight,
                      size: 20,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A floating action button for starting new conversations
class NewConversationFAB extends StatelessWidget {
  final VoidCallback onPressed;
  final bool isVisible;

  const NewConversationFAB({
    super.key,
    required this.onPressed,
    this.isVisible = true,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: isVisible ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 200),
      child: FloatingActionButton.extended(
        onPressed: onPressed,
        icon: const Icon(Icons.add),
        label: Text(AppLocalizations.of(context).messageInputNewChat),
        backgroundColor: AppTheme.colorsOf(context).primary,
        foregroundColor: AppTheme.colorsOf(context).textColor,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.borderRadiusM),
        ),
      ),
    );
  }
}

/// A model selector dropdown for the chat interface
class ModelSelector extends StatelessWidget {
  final List<String> models;
  final String? selectedModel;
  final Function(String?) onModelChanged;
  final bool isLoading;

  const ModelSelector({
    super.key,
    required this.models,
    this.selectedModel,
    required this.onModelChanged,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    if (models.isEmpty) {
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: AppTheme.spacingM,
          vertical: AppTheme.spacingS,
        ),
        decoration: BoxDecoration(
          color: AppTheme.colorsOf(context).warning.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppTheme.borderRadiusS),
          border: Border.all(
            color: AppTheme.colorsOf(context).warning.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.warning_outlined,
              color: AppTheme.colorsOf(context).warning,
              size: 16,
            ),
            SizedBox(width: AppTheme.spacingS),
            Text(
              AppLocalizations.of(context).messageInputNoModels,
              style: Theme.of(
                context,
              )
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppTheme.colorsOf(context).warning),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: AppTheme.spacingS),
      decoration: BoxDecoration(
        color: AppTheme.colorsOf(context).backgroundCard,
        borderRadius: BorderRadius.circular(AppTheme.borderRadiusS),
        border: Border.all(
          color: AppTheme.colorsOf(context).secondary.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selectedModel,
          hint: Text(
            AppLocalizations.of(context).messageInputSelectModel,
            style: Theme.of(
              context,
            )
                .textTheme
                .bodySmall
                ?.copyWith(color: AppTheme.colorsOf(context).textColorLight),
          ),
          items: models.map((model) {
            return DropdownMenuItem(
              value: model,
              child: Row(
                children: [
                  Icon(Icons.smart_toy,
                      color: AppTheme.colorsOf(context).primary, size: 16),
                  SizedBox(width: AppTheme.spacingS),
                  Flexible(
                    child: Text(
                      model,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.colorsOf(context).textColor,
                          ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
          onChanged: isLoading ? null : onModelChanged,
          style: Theme.of(
            context,
          )
              .textTheme
              .bodySmall
              ?.copyWith(color: AppTheme.colorsOf(context).textColor),
          dropdownColor: AppTheme.colorsOf(context).backgroundCard,
          icon: Icon(
            Icons.arrow_drop_down,
            color: AppTheme.colorsOf(context).textColorLight,
            size: 20,
          ),
        ),
      ),
    );
  }
}

/// Intent for sending a message via keyboard shortcut.
class _SendMessageIntent extends Intent {
  final _MessageInputState state;
  const _SendMessageIntent(this.state);
}
