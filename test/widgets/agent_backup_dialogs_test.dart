// Agent backup passphrase dialogs (part of #1123): passphrase rules, show and
// hide, wrong-passphrase handling and the restore confirmation wiring.
@Timeout(Duration(minutes: 3))
library;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/agent_backup_service.dart';
import 'package:pistisai/widgets/agent_backup_dialogs.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kdf = AgentBackupKdfParams(memoryKiB: 8, iterations: 1, parallelism: 1);
const _goodPass = 'correct horse battery';

Future<AgentBackupService> _newService() async {
  SharedPreferences.setMockInitialValues({});
  final brain = LocalBrain.withExecutor(NativeDatabase.memory());
  await brain.customSelect('SELECT 1').get();
  await brain.ensureHubChannelTables();
  addTearDown(brain.close);
  return AgentBackupService(brain: brain, kdfParams: _kdf);
}

/// Opens a dialog from a button and records what it returned.
class _Harness {
  _Harness(this.locale);
  final Locale locale;
  Object? result;
  bool returned = false;

  Future<void> pump(
    WidgetTester tester,
    Future<Object?> Function(BuildContext) launch,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await launch(context);
              returned = true;
            },
            child: const Text('launch'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('launch'));
    await tester.pumpAndSettle();
  }
}

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(AlertDialog)));

TextField _field(WidgetTester tester, int index) =>
    tester.widget<TextField>(find.byType(TextField).at(index));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final locale in const [Locale('en'), Locale('fr')]) {
    group('create dialog (${locale.languageCode})', () {
      late int createCalls;
      late String? lastPassphrase;
      late _Harness harness;

      Future<void> open(WidgetTester tester) async {
        createCalls = 0;
        lastPassphrase = null;
        harness = _Harness(locale);
        await harness.pump(
          tester,
          (context) => showAgentBackupCreateDialog(
            context,
            create: (passphrase) async {
              createCalls++;
              lastPassphrase = passphrase;
              return 'encrypted-content';
            },
          ),
        );
      }

      Future<void> tapCreate(WidgetTester tester) async {
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
      }

      testWidgets('shows the lost-passphrase warning', (tester) async {
        await open(tester);
        final l10n = _l10n(tester);
        expect(
            find.text(l10n.configAgentBackupPassphraseWarning), findsOneWidget);
        expect(
            find.text(l10n.configAgentBackupPassphraseTitle), findsOneWidget);
      });

      testWidgets('rejects a passphrase shorter than the minimum',
          (tester) async {
        await open(tester);
        final l10n = _l10n(tester);
        await tester.enterText(find.byType(TextField).at(0), 'too short');
        await tester.enterText(find.byType(TextField).at(1), 'too short');
        await tapCreate(tester);
        expect(
          find.text(l10n.configAgentBackupPassphraseTooShort(
              AgentBackupService.minPassphraseLength)),
          findsOneWidget,
        );
        expect(createCalls, 0);
        expect(harness.returned, isFalse);
      });

      testWidgets('rejects a confirmation that does not match', (tester) async {
        await open(tester);
        final l10n = _l10n(tester);
        await tester.enterText(find.byType(TextField).at(0), _goodPass);
        await tester.enterText(find.byType(TextField).at(1), '${_goodPass}x');
        await tapCreate(tester);
        expect(find.text(l10n.configAgentBackupPassphraseMismatch),
            findsOneWidget);
        expect(createCalls, 0);
        expect(harness.returned, isFalse);
        expect(find.byType(AlertDialog), findsOneWidget);
      });

      testWidgets('show and hide toggles both fields', (tester) async {
        await open(tester);
        final l10n = _l10n(tester);
        expect(_field(tester, 0).obscureText, isTrue);
        expect(_field(tester, 1).obscureText, isTrue);
        await tester.tap(find.byTooltip(l10n.configAgentBackupPassphraseShow));
        await tester.pump();
        expect(_field(tester, 0).obscureText, isFalse);
        expect(_field(tester, 1).obscureText, isFalse);
        await tester.tap(find.byTooltip(l10n.configAgentBackupPassphraseHide));
        await tester.pump();
        expect(_field(tester, 0).obscureText, isTrue);
        expect(_field(tester, 1).obscureText, isTrue);
      });

      testWidgets('returns the created content for a valid passphrase',
          (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField).at(0), _goodPass);
        await tester.enterText(find.byType(TextField).at(1), _goodPass);
        await tapCreate(tester);
        expect(createCalls, 1);
        expect(lastPassphrase, _goodPass);
        expect(harness.result, 'encrypted-content');
        expect(find.byType(AlertDialog), findsNothing);
      });

      testWidgets('cancel returns null and never calls create', (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField).at(0), _goodPass);
        await tester.enterText(find.byType(TextField).at(1), _goodPass);
        await tester.tap(find.byType(TextButton).last);
        await tester.pumpAndSettle();
        expect(harness.returned, isTrue);
        expect(harness.result, isNull);
        expect(createCalls, 0);
        expect(find.byType(AlertDialog), findsNothing);
      });

      testWidgets('a failing create shows the error and keeps the dialog',
          (tester) async {
        harness = _Harness(locale);
        await harness.pump(
          tester,
          (context) => showAgentBackupCreateDialog(
            context,
            create: (_) async => throw const AgentBackupException('disk full'),
          ),
        );
        await tester.enterText(find.byType(TextField).at(0), _goodPass);
        await tester.enterText(find.byType(TextField).at(1), _goodPass);
        await tapCreate(tester);
        expect(find.text('disk full'), findsOneWidget);
        expect(harness.returned, isFalse);
      });
    });

    group('unlock dialog (${locale.languageCode})', () {
      testWidgets('wrong passphrase shows the error and keeps the dialog open',
          (tester) async {
        var calls = 0;
        final harness = _Harness(locale);
        await harness.pump(
          tester,
          (context) => showAgentBackupUnlockDialog(
            context,
            open: (_) async {
              calls++;
              throw const AgentBackupWrongPassphraseException();
            },
          ),
        );
        final l10n = _l10n(tester);
        await tester.enterText(find.byType(TextField), 'not the passphrase');
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(
            find.text(l10n.configAgentBackupWrongPassphrase), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(harness.returned, isFalse);
        // The person can try again.
        expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
            isNotNull);
      });

      testWidgets('correct passphrase closes the dialog and returns',
          (tester) async {
        final service = await _newService();
        final content = (await tester
            .runAsync(() => service.createSnapshot(passphrase: _goodPass)))!;
        final harness = _Harness(locale);
        await harness.pump(
          tester,
          (context) => showAgentBackupUnlockDialog(
            context,
            open: (passphrase) => service.open(content, passphrase: passphrase),
          ),
        );
        await tester.enterText(find.byType(TextField), _goodPass);
        await tester.tap(find.byType(FilledButton));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pumpAndSettle();
        expect(harness.returned, isTrue);
        expect(harness.result, isA<AgentBackupOpened>());
        expect(find.byType(AlertDialog), findsNothing);
      });

      testWidgets('cancel returns null without opening', (tester) async {
        var calls = 0;
        final harness = _Harness(locale);
        await harness.pump(
          tester,
          (context) => showAgentBackupUnlockDialog(
            context,
            open: (_) async {
              calls++;
              throw const AgentBackupWrongPassphraseException();
            },
          ),
        );
        await tester.tap(find.byType(TextButton).last);
        await tester.pumpAndSettle();
        expect(harness.returned, isTrue);
        expect(harness.result, isNull);
        expect(calls, 0);
      });

      testWidgets('an empty passphrase is not submitted', (tester) async {
        var calls = 0;
        final harness = _Harness(locale);
        await harness.pump(
          tester,
          (context) => showAgentBackupUnlockDialog(
            context,
            open: (_) async {
              calls++;
              throw const AgentBackupWrongPassphraseException();
            },
          ),
        );
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        expect(calls, 0);
        expect(find.byType(AlertDialog), findsOneWidget);
      });

      testWidgets('show and hide toggles the field', (tester) async {
        final harness = _Harness(locale);
        await harness.pump(
          tester,
          (context) => showAgentBackupUnlockDialog(
            context,
            open: (_) async =>
                throw const AgentBackupWrongPassphraseException(),
          ),
        );
        final l10n = _l10n(tester);
        expect(_field(tester, 0).obscureText, isTrue);
        await tester.tap(find.byTooltip(l10n.configAgentBackupPassphraseShow));
        await tester.pump();
        expect(_field(tester, 0).obscureText, isFalse);
      });
    });
  }
}
