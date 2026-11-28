import 'package:flutter/material.dart';

import '../../brand/brand.dart';
import '../../di/locator.dart' as di;
import '../../l10n/app_localizations.dart';
import '../../services/account_deletion_service.dart';
import '../../services/auth_service.dart';

/// "Delete my account" control for Settings.
///
/// Shown only while the user is signed in to a cloud account: with no cloud
/// account there is nothing on the server to delete. It never reports success
/// unless the server confirmed the deletion; only then is the user signed
/// out. Local data on this device is not touched (it has its own delete under
/// Configuration).
class AccountDeletionTile extends StatelessWidget {
  const AccountDeletionTile({
    super.key,
    AuthService? authService,
    AccountDeletionService? service,
  })  : _authService = authService,
        _service = service;

  final AuthService? _authService;
  final AccountDeletionService? _service;

  AuthService? get _auth {
    final injected = _authService;
    if (injected != null) return injected;
    if (di.serviceLocator.isRegistered<AuthService>()) {
      return di.serviceLocator<AuthService>();
    }
    return null;
  }

  AccountDeletionService? get _deletion {
    final injected = _service;
    if (injected != null) return injected;
    if (di.serviceLocator.isRegistered<AccountDeletionService>()) {
      return di.serviceLocator<AccountDeletionService>();
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final auth = _auth;
    if (auth == null) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: auth.isAuthenticated,
      builder: (context, signedIn, _) {
        final service = _deletion;
        if (!signedIn || service == null) return const SizedBox.shrink();
        final l10n = AppLocalizations.of(context);
        final scheme = Theme.of(context).colorScheme;
        return Card(
          child: ListTile(
            leading: Icon(Icons.person_remove_outlined, color: scheme.error),
            title: Text(l10n.accountDeletionTitle),
            subtitle: Text(
              l10n.accountDeletionSubtitle(Brand.current.productName),
            ),
            onTap: () => _start(context, auth, service),
          ),
        );
      },
    );
  }

  Future<void> _start(
    BuildContext context,
    AuthService auth,
    AccountDeletionService service,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AccountDeletionDialog(service: service),
    );
    if (deleted != true) return;
    // The server confirmed the deletion. Signing out is best effort: the
    // account is gone either way.
    try {
      await auth.logout();
    } catch (_) {}
    messenger.showSnackBar(SnackBar(content: Text(l10n.accountDeletionDone)));
  }
}

/// Explains the deletion, requires the confirmation phrase, then calls the
/// server. Pops `true` only when the server confirmed; on any error it stays
/// open and shows the reason.
class AccountDeletionDialog extends StatefulWidget {
  const AccountDeletionDialog({super.key, required this.service});

  final AccountDeletionService service;

  @override
  State<AccountDeletionDialog> createState() => _AccountDeletionDialogState();
}

class _AccountDeletionDialogState extends State<AccountDeletionDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  AccountDeletionException? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _phraseTyped =>
      _controller.text.trim() == AccountDeletionService.confirmationPhrase;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.deleteAccount();
    } on AccountDeletionException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
      return;
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AccountDeletionException(
            AccountDeletionFailure.server,
            detail: e.runtimeType.toString(),
          );
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  String _errorText(AppLocalizations l10n, AccountDeletionException e) {
    switch (e.failure) {
      case AccountDeletionFailure.cloudOff:
        return l10n.accountDeletionErrorCloudOff;
      case AccountDeletionFailure.rateLimited:
        return l10n.accountDeletionErrorRateLimited;
      case AccountDeletionFailure.unauthorized:
        return l10n.accountDeletionErrorUnauthorized;
      case AccountDeletionFailure.subscriptionActive:
        return l10n.accountDeletionErrorSubscriptionActive;
      case AccountDeletionFailure.network:
        return l10n.accountDeletionErrorNetwork;
      case AccountDeletionFailure.server:
        return l10n.accountDeletionErrorServer(e.detail);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final error = _error;
    return AlertDialog(
      title: Text(l10n.accountDeletionDialogTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.accountDeletionDialogBody(Brand.current.productName)),
            const SizedBox(height: 12),
            Text(l10n.accountDeletionLocalDataNote),
            const SizedBox(height: 12),
            Text(
              l10n.accountDeletionTypePrompt(
                AccountDeletionService.confirmationPhrase,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              enabled: !_busy,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l10n.accountDeletionPhraseLabel,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_busy) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(l10n.accountDeletionWorking)),
                ],
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorText(l10n, error),
                style: TextStyle(color: scheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: scheme.error),
          onPressed: (_phraseTyped && !_busy) ? _submit : null,
          child: Text(l10n.accountDeletionConfirmAction),
        ),
      ],
    );
  }
}
