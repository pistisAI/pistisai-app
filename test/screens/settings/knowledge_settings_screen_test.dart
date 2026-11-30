// Settings screen for the permissioned business knowledge layer (#1178):
// add / re-index / remove folders, honest status labels, nothing read outside
// the chosen folder.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/settings/knowledge_settings_screen.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late Directory docs;
  late Directory sibling;
  late LocalBrain brain;
  late KnowledgeBaseService service;
  final shotKey = GlobalKey();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('knowledge_ui_');
    docs = Directory('${tmp.path}/docs')..createSync();
    sibling = Directory('${tmp.path}/docs-private')..createSync();
    File('${docs.path}/a.txt').writeAsStringSync('Quarterly invoice notes');
    File('${docs.path}/b.md').writeAsStringSync('# Garden plan\nTulips');
    File('${docs.path}/c.pdf').writeAsStringSync('%PDF- not indexed');
    File('${sibling.path}/secret.txt').writeAsStringSync('invoice secret');
    brain = LocalBrain.withExecutor(NativeDatabase.memory());
    service = KnowledgeBaseService(brain: brain);
  });

  tearDown(() async {
    await brain.close();
    tmp.deleteSync(recursive: true);
  });

  Widget app({Locale locale = const Locale('en'), String? picked}) {
    return MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: RepaintBoundary(
        key: shotKey,
        child: KnowledgeSettingsScreen(
          service: service,
          pickDirectory: () async => picked,
        ),
      ),
    );
  }

  Future<void> shot(WidgetTester tester, String name) async {
    final dir = Platform.environment['KNOWLEDGE_UI_SHOTS'];
    if (dir == null) return;
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() async {
      final boundary =
          shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  // Real file and database work needs the real event loop.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
    }
  }

  testWidgets('"Use my documents" is off by default and the switch saves it',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(700, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await settle(tester);
    final prefs = SettingsPreferenceService();
    expect(await prefs.isUseDocumentsInChatEnabled(), isFalse);
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await settle(tester);
    expect(await prefs.isUseDocumentsInChatEnabled(), isTrue);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue);
    expect(find.textContaining('no document text is sent'), findsOneWidget);
  });

  testWidgets('empty state says nothing is read and is honest about limits',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(700, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await settle(tester);
    expect(
        find.text('No folder allowed yet. Nothing is read.'), findsOneWidget);
    expect(find.text('PDF files are not indexed yet.'), findsOneWidget);
    expect(find.text('Use my documents in chat'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse);
    expect(find.textContaining('Local embeddings are not turned on'),
        findsOneWidget);
    await shot(tester, 'knowledge_empty_en');
  });

  testWidgets('add, re-index, remove a folder; sibling is never read',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(700, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(picked: docs.path));
    await settle(tester);

    await tester.tap(find.text('Add folder'));
    await settle(tester);
    expect(find.text('Nothing indexed yet'), findsOneWidget);

    await tester.tap(find.text('Re-index').first);
    await tester.pump();
    for (var i = 0;
        i < 20 && find.text('Indexing...').evaluate().isNotEmpty;
        i++) {
      await settle(tester);
    }
    // a.txt and b.md only: the PDF and the sibling folder are not read.
    expect(find.textContaining('2 files indexed'), findsOneWidget);
    expect(
        find.textContaining('Last re-index: 2 new or changed'), findsOneWidget);
    expect(find.textContaining('Last file indexed:'), findsOneWidget);
    expect(await service.listFolders(), hasLength(1));
    expect((await tester.runAsync(() => service.search('secret')))!.results,
        isEmpty);
    await shot(tester, 'knowledge_indexed_en');

    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await settle(tester);
    await settle(tester);
    expect(
        find.text('No folder allowed yet. Nothing is read.'), findsOneWidget);
    final rows = await tester.runAsync(() => brain
        .customSelect('SELECT COUNT(*) AS c FROM knowledge_chunks')
        .getSingle());
    expect(rows!.read<int>('c'), 0);
  });

  testWidgets('cancelling the picker adds nothing', (tester) async {
    await tester.pumpWidget(app(picked: null));
    await settle(tester);
    await tester.tap(find.text('Add folder'));
    await settle(tester);
    expect(await tester.runAsync(() => service.listFolders()), isEmpty);
  });

  testWidgets('French strings render', (tester) async {
    await tester.binding.setSurfaceSize(const Size(700, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(locale: const Locale('fr')));
    await settle(tester);
    expect(find.text('Ajouter un dossier'), findsOneWidget);
    expect(find.text('Les fichiers PDF ne sont pas encore indexés.'),
        findsOneWidget);
    await shot(tester, 'knowledge_empty_fr');
  });
}
