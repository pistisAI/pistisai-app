// Config screen restore wiring (part of #1123): the service must never write
// a restore until the person confirms, and an unencrypted (legacy) file needs
// the explicit "Restore anyway" step.
@Timeout(Duration(minutes: 3))
library;

import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/di/locator.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/config/config_screen.dart';
import 'package:pistisai/services/agent_backup_service.dart';
import 'package:pistisai/services/auto_update_service.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/settings_import_export_service.dart';
import 'package:pistisai/services/settings_preference_service.dart' as settings;
import 'package:pistisai/services/theme_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kdf = AgentBackupKdfParams(memoryKiB: 8, iterations: 1, parallelism: 1);
const _pass = 'correct horse battery';

/// Picks a fixed file instead of opening a native dialog.
class _FakeFileSelector extends FileSelectorPlatform {
  _FakeFileSelector(this.content);
  final String content;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async =>
      XFile.fromData(Uint8List.fromList(content.codeUnits), name: 'b.json');
}

/// Real encrypted opening, with the destructive step recorded, not run.
class _SpyBackupService extends AgentBackupService {
  _SpyBackupService({required super.brain, required this.encrypted})
      : super(kdfParams: _kdf);

  final String encrypted;
  final List<String> openCalls = [];
  int restoreCalls = 0;
  bool? acceptUnencryptedSeen;

  @override
  Future<AgentBackupOpened> open(String content, {String? passphrase}) {
    openCalls.add(passphrase ?? '<none>');
    // The picked file is only a stand-in; open a real encrypted snapshot so
    // the screen gets a genuine AgentBackupOpened.
    return super.open(encrypted, passphrase: passphrase ?? _pass);
  }

  @override
  Future<AgentBackupManifest> restoreOpened(
    AgentBackupOpened opened, {
    required bool confirmed,
    bool acceptUnencrypted = false,
  }) async {
    restoreCalls++;
    acceptUnencryptedSeen = acceptUnencrypted;
    return opened.manifest;
  }

  @override
  Future<AgentBackupRefreshResult> refreshRunningApp() async =>
      AgentBackupRefreshResult(reloaded: const [], failed: const {});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late settings.SettingsPreferenceService settingsService;
  late ConnectionManagerService connectionManager;
  late ThemeProvider themeProvider;
  late _SpyBackupService service;
  late FileSelectorPlatform originalSelector;

  setUp(() async {
    originalSelector = FileSelectorPlatform.instance;
    SharedPreferences.setMockInitialValues({});
    await serviceLocator.reset();
    settingsService = settings.SettingsPreferenceService();
    serviceLocator.registerSingleton<settings.SettingsPreferenceService>(
      settingsService,
    );
    serviceLocator.registerSingleton<SettingsImportExportService>(
      SettingsImportExportService(preferencesService: settingsService),
    );
    connectionManager = ConnectionManagerService(
      hermesStreamingService: HermesStreamingService(),
      settingsPreferenceService: settingsService,
      autoDetectOnInitialize: false,
    );
    themeProvider = ThemeProvider(skipLoad: true);
    final brain = LocalBrain.withExecutor(NativeDatabase.memory());
    await brain.customSelect('SELECT 1').get();
    await brain.ensureHubChannelTables();
    addTearDown(brain.close);
    final encrypted = await AgentBackupService(brain: brain, kdfParams: _kdf)
        .createSnapshot(passphrase: _pass);
    service = _SpyBackupService(brain: brain, encrypted: encrypted);
    serviceLocator.registerSingleton<AgentBackupService>(service);
  });

  tearDown(() async {
    FileSelectorPlatform.instance = originalSelector;
    connectionManager.dispose();
    await serviceLocator.reset();
  });

  Future<AppLocalizations> pumpRestore(
    WidgetTester tester, {
    required String pickedFile,
    required Locale locale,
  }) async {
    FileSelectorPlatform.instance = _FakeFileSelector(pickedFile);
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/config',
      routes: [
        GoRoute(
          path: '/config',
          builder: (context, state) => const ConfigScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ConnectionManagerService>.value(
            value: connectionManager,
          ),
          ChangeNotifierProvider<AutoUpdateService>.value(
            value: AutoUpdateService(),
          ),
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(Scaffold).first));
    await tester.tap(find.widgetWithText(Tab, l10n.configTabStorage));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.configAgentBackupRestore));
    await tester.pumpAndSettle();
    return l10n;
  }

  // A file that is clearly an old unencrypted snapshot.
  const legacyFile = '{"format":"${AgentBackupService.format}",'
      '"payload":"{}"}';
  // Any other file goes through the passphrase dialog.
  const encryptedFile = '{"format":"${AgentBackupService.format}",'
      '"formatVersion":2}';

  for (final locale in const [Locale('en'), Locale('fr')]) {
    group('restore (${locale.languageCode})', () {
      testWidgets('encrypted: nothing is restored until Restore is confirmed',
          (tester) async {
        final l10n = await pumpRestore(tester,
            pickedFile: encryptedFile, locale: locale);
        await tester.enterText(find.byType(TextField), _pass);
        await tester.tap(find.text(l10n.configAgentBackupUnlockAction));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pumpAndSettle();

        // Unlocked, but the confirmation is showing and nothing was written.
        expect(find.text(l10n.configAgentBackupRestoreTitle), findsOneWidget);
        expect(find.text(l10n.configAgentBackupLegacyWarning), findsNothing);
        expect(service.restoreCalls, 0);

        // Cancel at the confirmation: still nothing written.
        await tester.tap(find.text(l10n.commonCancel));
        await tester.pumpAndSettle();
        expect(service.restoreCalls, 0);
      });

      testWidgets('encrypted: confirming restores exactly once',
          (tester) async {
        final l10n = await pumpRestore(tester,
            pickedFile: encryptedFile, locale: locale);
        await tester.enterText(find.byType(TextField), _pass);
        await tester.tap(find.text(l10n.configAgentBackupUnlockAction));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.configAgentBackupRestoreAction));
        await tester.pumpAndSettle();
        expect(service.restoreCalls, 1);
        expect(service.acceptUnencryptedSeen, isFalse);
      });

      testWidgets('cancelling the passphrase dialog never restores',
          (tester) async {
        final l10n = await pumpRestore(tester,
            pickedFile: encryptedFile, locale: locale);
        await tester.tap(find.text(l10n.commonCancel));
        await tester.pumpAndSettle();
        expect(service.openCalls, isEmpty);
        expect(service.restoreCalls, 0);
      });

      testWidgets('legacy file: warning shown, cancel restores nothing',
          (tester) async {
        final l10n =
            await pumpRestore(tester, pickedFile: legacyFile, locale: locale);
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pumpAndSettle();
        expect(find.text(l10n.configAgentBackupLegacyTitle), findsOneWidget);
        expect(
          find.textContaining(l10n.configAgentBackupLegacyWarning),
          findsOneWidget,
        );
        // No passphrase dialog for a plain file, and no plain "Restore".
        expect(find.byType(TextField), findsNothing);
        expect(find.text(l10n.configAgentBackupRestoreAction), findsNothing);
        expect(service.restoreCalls, 0);

        await tester.tap(find.text(l10n.commonCancel));
        await tester.pumpAndSettle();
        expect(service.restoreCalls, 0);
      });

      testWidgets('legacy file: only "Restore anyway" proceeds',
          (tester) async {
        final l10n =
            await pumpRestore(tester, pickedFile: legacyFile, locale: locale);
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pumpAndSettle();
        expect(service.restoreCalls, 0);
        await tester.tap(find.text(l10n.configAgentBackupLegacyAction));
        await tester.pumpAndSettle();
        expect(service.restoreCalls, 1);
        expect(service.acceptUnencryptedSeen, isTrue);
      });
    });
  }
}
