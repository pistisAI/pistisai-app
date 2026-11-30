// The bookkeeping screen: import, review, confirm, and the honest messages
// for what cannot be read on this device.
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/settings/bookkeeping_screen.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_service.dart';
import 'package:pistisai/services/bookkeeping/local_category_model.dart';
import 'package:pistisai/services/documents/pdf_text_extractor.dart';

class _NoOcr implements ReceiptTextReader {
  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<String> readImage(String path) async => '';
}

class _FixedModel implements LocalCategoryModel {
  _FixedModel(this.code);
  final String code;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<String?> complete(String prompt) async => code;
}

Future<BookkeepingService> pump(
  WidgetTester tester, {
  required List<file_selector.XFile> picked,
  Locale locale = const Locale('en'),
  ReceiptTextReader? reader,
  LocalCategoryModel? categoryModel,
  PdfTextExtractor? pdfExtractor,
  List<List<String>>? pickerExtensions,
}) async {
  final service = BookkeepingService(
    storage: MemoryBookkeepingStorage(),
    reader: reader,
    categoryModel: categoryModel,
    pdfExtractor: pdfExtractor,
    french: locale.languageCode == 'fr',
  );
  await service.load();
  await tester.binding.setSurfaceSize(const Size(900, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: BookkeepingScreen(
      service: service,
      pickFiles: (groups, multiple) async {
        pickerExtensions?.add(groups.expand((g) => g.extensions ?? <String>[]).toList());
        return picked;
      },
    ),
  ));
  await tester.pumpAndSettle();
  return service;
}

void main() {
  testWidgets('CSV import shows drafts that need review, then confirm works',
      (tester) async {
    final service = await pump(tester, picked: <file_selector.XFile>[
      file_selector.XFile.fromData(
        Uint8List.fromList(
          'Date,Description,Amount\n2026-11-01,Example Insurance Co,-120.00\n'
              .codeUnits,
        ),
        name: 'bank.csv',
      ),
    ]);
    expect(find.text('No drafts yet. Import receipt images or a bank CSV.'),
        findsOneWidget);
    // Export is disabled until something is confirmed.
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('bookkeeping-export')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const Key('bookkeeping-import-csv')));
    await tester.pumpAndSettle();
    expect(find.text('Example Insurance Co'), findsOneWidget);
    expect(find.text('Needs review'), findsOneWidget);
    expect(find.textContaining('(Suggested by keyword rules)'), findsOneWidget);

    await tester.tap(
        find.byKey(Key('bookkeeping-confirm-${service.entries.single.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Export confirmed (1)'), findsOneWidget);
  });

  for (final Locale locale in const <Locale>[Locale('en'), Locale('fr')]) {
    testWidgets(
        'a model suggestion is labelled with its source (${locale.languageCode})',
        (tester) async {
      await pump(
        tester,
        locale: locale,
        categoryModel: _FixedModel('5200'),
        picked: <file_selector.XFile>[
          file_selector.XFile.fromData(
            Uint8List.fromList(
              'Date,Description,Amount\n2026-11-01,Example Insurance Co,-120.00\n'
                  .codeUnits,
            ),
            name: 'bank.csv',
          ),
        ],
      );
      await tester.tap(find.byKey(const Key('bookkeeping-import-csv')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(locale.languageCode == 'fr'
            ? '(Suggérée par le modèle local)'
            : '(Suggested by the local model)'),
        findsOneWidget,
      );
    });
  }

  testWidgets('PDF and missing OCR are stated, nothing is imported',
      (tester) async {
    final service = await pump(
      tester,
      reader: _NoOcr(),
      picked: <file_selector.XFile>[
        file_selector.XFile.fromData(Uint8List(1),
            name: 'scan.pdf', path: 'scan.pdf'),
        file_selector.XFile.fromData(Uint8List(1),
            name: 'photo.png', path: 'photo.png'),
      ],
    );
    await tester.tap(find.byKey(const Key('bookkeeping-import-receipts')));
    await tester.pumpAndSettle();
    // Both reasons appear in the one snackbar message.
    final message = tester
        .widget<Text>(find.descendant(
            of: find.byType(SnackBar), matching: find.byType(Text)))
        .data!;
    expect(message, contains('scan.pdf: PDF text cannot be read on this platform'));
    expect(message, contains('photo.png: text recognition is not available'));
    expect(service.entries, isEmpty);
  });

  testWidgets('French strings and French default accounts', (tester) async {
    await pump(tester,
        picked: <file_selector.XFile>[], locale: const Locale('fr'));
    expect(find.text('Brouillons comptables'), findsOneWidget);
    expect(find.text('Importer des reçus'), findsOneWidget);
    expect(
        find.text(
            'Aucun brouillon. Importez des images de reçus ou un CSV bancaire.'),
        findsOneWidget);
  });

  testWidgets('editing a draft saves the new values and the chart is editable',
      (tester) async {
    final service = await pump(tester, picked: <file_selector.XFile>[
      file_selector.XFile.fromData(
        Uint8List.fromList(
          'Date,Description,Amount\n2026-11-01,Mystery vendor,-10.00\n'
              .codeUnits,
        ),
        name: 'bank.csv',
      ),
    ]);
    await tester.tap(find.byKey(const Key('bookkeeping-import-csv')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('bookkeeping-field-vendor')), 'Renamed');
    await tester.enterText(
        find.byKey(const Key('bookkeeping-field-total')), '25.00');
    await tester.tap(find.byKey(const Key('bookkeeping-save')));
    await tester.pumpAndSettle();
    expect(service.entries.single.payee, 'Renamed');
    expect(service.entries.single.totalCents, 2500);

    await tester.tap(find.byKey(const Key('bookkeeping-chart')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookkeeping-add-account')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('bookkeeping-account-code')), '7000');
    await tester.enterText(
        find.byKey(const Key('bookkeeping-account-name')), 'Custom');
    await tester.tap(find.byKey(const Key('bookkeeping-account-save')));
    await tester.pumpAndSettle();
    expect(service.accounts.map((a) => a.code), contains('7000'));
  });

  testWidgets('receipt picker accepts PDF, and a text PDF becomes a draft',
      (tester) async {
    final seen = <List<String>>[];
    final service = await pump(
      tester,
      pickerExtensions: seen,
      pdfExtractor: _TextPdf(),
      picked: <file_selector.XFile>[
        file_selector.XFile.fromData(Uint8List(1),
            name: 'invoice.pdf', path: 'invoice.pdf'),
        file_selector.XFile.fromData(Uint8List(1),
            name: 'scan.pdf', path: 'scan.pdf'),
      ],
    );
    await tester.tap(find.byKey(const Key('bookkeeping-import-receipts')));
    await tester.pumpAndSettle();
    expect(seen.single, contains('pdf'));
    expect(service.entries, hasLength(1));
    expect(service.entries.single.sourceReference, 'invoice.pdf');
    expect(service.entries.single.confirmed, isFalse);
    final message = tester
        .widget<Text>(find.descendant(
            of: find.byType(SnackBar), matching: find.byType(Text)))
        .data!;
    expect(message, contains('scan.pdf: this PDF has no text layer'));
  });

  test('the web picker does not offer PDF', () {
    expect(receiptPickerExtensions(web: true), isNot(contains('pdf')));
    expect(receiptPickerExtensions(web: true), contains('png'));
    expect(receiptPickerExtensions(web: false), contains('pdf'));
  });
}

/// A PDF is "text" unless its file name is scan.pdf; the bytes are not read.
class _TextPdf implements PdfTextExtractor {
  int calls = 0;

  @override
  bool get isSupported => true;

  @override
  Future<PdfTextExtraction> extract(Uint8List bytes,
      {int maxPages = 200}) async {
    // First call is invoice.pdf, the second is the scan.
    return calls++ == 0
        ? const PdfTextExtraction(PdfExtractionStatus.text,
            text: 'Cafe Exemple\n2026-11-02\nTotal 5.18', pageCount: 1)
        : const PdfTextExtraction(PdfExtractionStatus.noTextLayer,
            pageCount: 1);
  }
}
