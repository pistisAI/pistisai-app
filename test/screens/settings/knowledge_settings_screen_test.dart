// Settings screen for the permissioned business knowledge layer (#1178):
// add / re-index / remove folders, honest status labels, nothing read outside
// the chosen folder.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/settings/knowledge_settings_screen.dart';
import 'package:pistisai/services/documents/pdf_text_extractor.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_client.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_detector.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stands in for PDFium so the widget test needs no native library: a PDF
/// whose bytes contain TEXTPDF has a text layer, any other has none.
class _FakePdfExtractor implements PdfTextExtractor {
  @override
  bool get isSupported => true;

  @override
  Future<PdfTextExtraction> extract(Uint8List bytes,
      {int maxPages = 200}) async {
    return String.fromCharCodes(bytes).contains('TEXTPDF')
        ? const PdfTextExtraction(PdfExtractionStatus.text,
            text: 'Supplier statement from a PDF', pageCount: 1)
        : const PdfTextExtraction(PdfExtractionStatus.noTextLayer,
            pageCount: 1);
  }
}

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
    File('${docs.path}/c.pdf').writeAsStringSync('%PDF- TEXTPDF');
    File('${docs.path}/scan.pdf').writeAsStringSync('%PDF- image only');
    File('${sibling.path}/secret.txt').writeAsStringSync('invoice secret');
    brain = LocalBrain.withExecutor(NativeDatabase.memory());
    service =
        KnowledgeBaseService(brain: brain, pdfExtractor: _FakePdfExtractor());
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
    expect(find.textContaining('PDFs are indexed from their text layer'),
        findsOneWidget);
    expect(find.textContaining('are not indexed yet'), findsNothing);
    expect(find.text('Use my documents in chat'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse);
    expect(find.textContaining('keywords only. No embedding model was found'),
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
    // a.txt, b.md and the text PDF; the scanned PDF is listed as skipped and
    // the sibling folder is not read.
    expect(find.textContaining('3 files indexed'), findsOneWidget);
    expect(find.textContaining('Last re-index: 3 new or changed'),
        findsOneWidget);
    expect(find.textContaining('1 skipped'), findsOneWidget);
    expect(find.text('1 PDF has no text layer and is not searchable'),
        findsOneWidget);
    expect(find.text('scan.pdf: no text layer (scanned)'), findsOneWidget);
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
    expect(find.textContaining('Les PDF sont indexés à partir de leur couche'),
        findsOneWidget);
    await shot(tester, 'knowledge_empty_fr');
  });

  testWidgets('with no embedding model the page says keywords only',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(700, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await settle(tester);
    expect(find.textContaining('keywords only'), findsOneWidget);
    expect(find.textContaining('local embeddings,'), findsNothing);
    expect(find.textContaining('loopback addresses only'), findsOneWidget);
  });

  testWidgets('a detected local model is named, in English and French',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(700, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    service = KnowledgeBaseService(
      brain: brain,
      pdfExtractor: _FakePdfExtractor(),
      embeddingDetector: () async => KnowledgeEmbeddingSelection(
        provider: KnowledgeEmbeddingProvider.ollama,
        baseUri: Uri.parse('http://127.0.0.1:11434'),
        client: OllamaEmbeddingClient(
          baseUri: Uri.parse('http://127.0.0.1:11434'),
          model: 'nomic-embed-text:latest',
        ),
      ),
    );
    await tester.pumpWidget(app());
    await settle(tester);
    expect(
        find.textContaining(
            'local embeddings, Ollama, model nomic-embed-text:latest'),
        findsOneWidget);
    expect(find.textContaining('keywords only'), findsNothing);

    await tester.pumpWidget(app(locale: const Locale('fr')));
    await settle(tester);
    expect(
        find.textContaining('embeddings locaux, Ollama, modèle '
            'nomic-embed-text:latest'),
        findsOneWidget);
  });
}
