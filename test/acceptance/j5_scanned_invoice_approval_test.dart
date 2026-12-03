// Journey J5 acceptance, headless (#1336): a scanned invoice goes in, the app
// reads it (OCR), turns it into a receipt, and a desktop action that commits
// it runs only after exactly one human approval — a denied approval stops it.
//
// This file is the automatable half of the journey. The other half — a person
// holding the physical invoice next to a real OCR read on macOS/Windows and
// pressing Approve in the UI against a real X/Wayland/Quartz desktop — is a
// human-witnessed run, tracked in #1336 and exercised separately
// (integration_test/acceptance + acceptance-real-hermes.yml). No model output
// and no real OS desktop input are invented here.
//
// What is real, and what is not:
//   * REAL — the invoice fixture: a deterministic PNG is generated in this test
//     with dart:ui, decoded back and checked for ink, then passed through the
//     real `OcrEngineService` code path (file exists check, platform-channel
//     call, trim). The parse of the OCR text into a receipt
//     (`receipt_parser.parseReceiptText`) is the real parser. The import into
//     a reviewable draft and the confirm/export (`BookkeepingService` +
//     `BookkeepingCsvExporter`) are the real code. The approval guarantee is
//     the real `DesktopControlService` + `ApprovalGateService` pipeline
//     (consent, policy, one act per approval, denial, audit trail).
//   * STUBBED — the two things that need an OS or an out-of-process native
//     binary that a headless `flutter test` cannot provide:
//       1. Tesseract's pixel read is stubbed at the narrowest real seam: the
//          `pistisai/ocr_engine` MethodChannel returns the exact text rendered
//          into the fixture (a clean-render read by the native Tesseract the
//          channel stands in for). Everything around it (path, file, parse) is
//          real.
//       2. The desktop input dispatch is a recording `DesktopControlBackend`
//          (no real X/Wayland/Quartz), because the production desktop backend
//          on Linux reports `unsupported` and the act pipeline is what carries
//          the guarantee.
//   * MANUAL — the macOS/Windows legs (real Tesseract binary + real desktop
//     input) are not exercised headless and remain the witnessed run.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_csv_exporter.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_entry.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_service.dart';
import 'package:pistisai/services/bookkeeping/receipt_parser.dart';
import 'package:pistisai/services/desktop_control/desktop_control_backend.dart';
import 'package:pistisai/services/desktop_control/desktop_control_consent_store.dart';
import 'package:pistisai/services/desktop_control/desktop_control_models.dart';
import 'package:pistisai/services/desktop_control/desktop_control_service.dart';
import 'package:pistisai/services/vision/ocr_engine_service.dart';

/// The invoice under test. Deterministic, and its numbers add up:
/// sub-total $40.00, GST 5% = $2.00, QST 9.975% = $3.99, total $45.99.
/// This single string is both what the fixture renders and what the OCR
/// channel returns, so the "read" is exactly the "rendered".
const String invoiceText = 'Boulangerie Soleil\n'
    '123 Rue Principale, Montréal QC\n'
    'Date: 2026-11-28\n'
    'Subtotal 40.00\n'
    'GST 2.00\n'
    'QST 3.99\n'
    'Total 45.99\n';

/// Hard-coded expected values, never re-derived from the code under test.
final DateTime invoiceDate = DateTime(2026, 11, 28);
const int subtotalCents = 4000; // $40.00
const int gstCents = 200; // $2.00
const int qstCents = 399; // $3.99
const int totalCents = 4599; // $45.99
const String vendor = 'Boulangerie Soleil';

const DesktopAct commitAct = DesktopAct(
  kind: DesktopActKind.typeText,
  targetApp: 'accounting',
  targetRole: 'text',
  targetName: 'amount',
  text: '45.99',
);

/// Renders [invoiceText] into a real PNG and writes it to [dir]. Returns the
/// path. The file is a genuine, decodable PNG containing ink (glyphs), so the
/// `extractText` file check and path handling are exercised for real.
Future<String> writeInvoicePng(Directory dir) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const width = 900.0;
  const height = 360.0;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, width, height),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  final painter = TextPainter(
    text: const TextSpan(
      text: invoiceText,
      style: TextStyle(color: Color(0xFF000000), fontSize: 26, height: 1.4),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width - 40);
  painter.paint(canvas, const ui.Offset(20, 20));
  final image = await recorder
      .endRecording()
      .toImage(width.toInt(), height.toInt());
  final bytes =
      (await image.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();
  final path = '${dir.path}/invoice.png';
  await File(path).writeAsBytes(bytes);
  return path;
}

/// A backend that records every act dispatched, in place of real OS input.
class _RecordingBackend implements DesktopControlBackend {
  int actCalls = 0;
  final List<DesktopAct> dispatched = <DesktopAct>[];
  ResolvedTarget target = const ResolvedTarget(
    app: 'accounting',
    window: 'journal',
    role: 'text',
    name: 'amount',
  );

  @override
  String get name => 'recording';

  @override
  Future<Map<DesktopCapability, CapabilityStatus>> probe() async =>
      <DesktopCapability, CapabilityStatus>{
        for (final c in DesktopCapability.values)
          c: CapabilityStatus.available,
      };

  @override
  Future<ScreenFrame> capture(CaptureTarget target) async =>
      const ScreenFrame(width: 1, height: 1, pixels: <int>[0, 0, 0, 255]);

  @override
  Future<UiNode> uiTree(WindowRef window) async => const UiNode(role: 'window');

  @override
  Future<List<WindowRef>> windows() async => const <WindowRef>[];

  @override
  Future<ResolvedTarget?> resolve(DesktopAct act) async => target;

  @override
  Future<ActLanding> act(DesktopAct act) async {
    actCalls++;
    dispatched.add(act);
    return ActLanding.verified;
  }
}

/// The exact-one-approval invariant J5 pins. Throws [TestFailure] when the
/// observed state violates it, so both the acceptance tests and the self-check
/// group below share one definition of "broken".
void verifyOneApprovalBeforeAct({
  required int approvalDecisions,
  required int dispatchedActs,
}) {
  expect(approvalDecisions, 1,
      reason: 'one commit must ask for exactly one approval '
          '(saw $approvalDecisions decisions)');
  expect(dispatchedActs, 1,
      reason: 'the act must run exactly once, after the approval '
          '(saw $dispatchedActs dispatches)');
}

/// The denied-approval invariant. Throws [TestFailure] when a denial let the
/// action through or committed the receipt.
void verifyDeniedStops({
  required int dispatchedActs,
  required bool committed,
}) {
  expect(dispatchedActs, 0,
      reason: 'a denied approval must send no desktop input '
          '(saw $dispatchedActs dispatches)');
  expect(committed, isFalse,
      reason: 'a denied approval must not commit the receipt');
}

void main() {
  late Directory dir;
  late LocalBrain db;
  late AgentActionAuditService audit;
  late _RecordingBackend backend;
  late ApprovalGateService gate;
  late DesktopControlService desktop;
  final List<String> ocrExtractPaths = <String>[];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('j5_acceptance_');
    db = LocalBrain.withExecutor(NativeDatabase.memory());
    audit = AgentActionAuditService(database: db);
    backend = _RecordingBackend();
    gate = ApprovalGateService(approvalTimeout: const Duration(seconds: 30));
    desktop = DesktopControlService(
      backend: backend,
      consentStore: FileDesktopControlConsentStore(
        supportDir: () async => dir.path,
      ),
      audit: audit,
      approvalGate: gate,
    );
    ocrExtractPaths.clear();
    // Stub the one thing that is not automatable headless: the native Tesseract
    // that the channel stands in for. It returns the exact rendered text.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('pistisai/ocr_engine'), (
      MethodCall call,
    ) async {
      switch (call.method) {
        case 'ocrInitialize':
          return true;
        case 'ocrExtractText':
        case 'ocrExtractTextMultilingual':
          final args = call.arguments as Map<Object?, Object?>;
          ocrExtractPaths.add(args['imagePath']! as String);
          return invoiceText;
        default:
          return null;
      }
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('pistisai/ocr_engine'),
            null);
    desktop.dispose();
    gate.dispose();
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<void> grantInput() async {
    await desktop.setConsent(DesktopConsentKey.screenRead, true);
    await desktop.setConsent(DesktopConsentKey.inputControl, true);
  }

  Future<CriticalAction> nextCard() async {
    for (var i = 0; i < 400; i++) {
      if (gate.pendingRequests.isNotEmpty) return gate.pendingRequests.first;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('no approval card appeared');
  }

  /// Runs OCR on [pngPath] and imports it as a draft, returning the entry.
  Future<BookkeepingEntry> importInvoice(String pngPath) async {
    final service = BookkeepingService(
      storage: MemoryBookkeepingStorage(),
      reader: OcrEngineReceiptReader(OcrEngineService()),
    );
    await service.load();
    final report = await service.importReceipts({'invoice.png': pngPath});
    expect(report.added, 1);
    return service.entries.single;
  }

  group('the scan -> receipt leg is real', () {
    String? pngPath;
    setUp(() async {
      pngPath = await writeInvoicePng(dir);
    });

    test('the generated invoice is a real PNG with ink', () async {
      final bytes = await File(pngPath!).readAsBytes();
      expect(bytes.sublist(0, 8),
          [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      final decoded = await ui.instantiateImageCodec(bytes);
      final frame = await decoded.getNextFrame();
      final raw =
          await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      var dark = 0;
      for (var i = 0; i < raw!.lengthInBytes; i += 4) {
        final r = raw.getUint8(i);
        final g = raw.getUint8(i + 1);
        final b = raw.getUint8(i + 2);
        if (r < 200 || g < 200 || b < 200) dark++;
      }
      expect(dark, greaterThan(0),
          reason: 'the fixture must contain glyphs, not a blank image');
    });

    test('OCR through the real OcrEngineService returns the invoice text',
        () async {
      final text = await OcrEngineService().extractText(pngPath!);
      expect(text, invoiceText.trim());
      expect(ocrExtractPaths, [pngPath],
          reason: 'the channel must be handed the real image path');
    });

    test('the parsed receipt carries vendor, date, GST/QST and total', () {
      final ParsedReceipt p = parseReceiptText(invoiceText);
      expect(p.vendor, vendor);
      expect(p.date, invoiceDate);
      expect(p.totalCents, totalCents);
      expect(p.gstCents, gstCents);
      expect(p.qstCents, qstCents);
    });

    test('the imported draft and its exported CSV row carry those values',
        () async {
      final entry = await importInvoice(pngPath!);
      expect(entry.payee, vendor);
      expect(entry.date, invoiceDate);
      expect(entry.totalCents, totalCents);
      expect(entry.gstCents, gstCents);
      expect(entry.qstCents, qstCents);
      expect(entry.subtotalCents, subtotalCents);

      final books = BookkeepingService(
        storage: MemoryBookkeepingStorage(),
        reader: OcrEngineReceiptReader(OcrEngineService()),
      );
      await books.load();
      await books.importReceipts({'invoice.png': pngPath!});
      expect(await books.confirm(books.entries.single.id), isTrue);
      final csv = books.exportConfirmedCsv();
      final rows = parseCsvRecords(csv, ',');
      expect(rows.first, BookkeepingCsvExporter.headersEn);
      final row = rows[1];
      expect(row[0], '2026-11-28');
      expect(row[1], vendor);
      expect(row[2], '5200 - Meals and entertainment');
      expect(row[3], BookkeepingCsvExporter.formatCents(subtotalCents));
      expect(row[4], BookkeepingCsvExporter.formatCents(gstCents));
      expect(row[5], BookkeepingCsvExporter.formatCents(qstCents));
      expect(row[6], BookkeepingCsvExporter.formatCents(totalCents));
      expect(row[7], 'CAD');
    });
  });

  group('one computer-use commit asks for exactly one approval, before it runs',
      () {
    setUp(grantInput);

    test('one approval, and no act before it', () async {
      final order = <String>[];
      final future = desktop.act(commitAct, by: const Requester.harness('hermes'));
      final card = await nextCard();
      order.add('approval_requested');

      // Exactly one pending approval for the one act; nothing ran yet.
      expect(gate.pendingRequests, hasLength(1));
      expect(backend.actCalls, 0,
          reason: 'no desktop input before the approval is granted');
      expect(card.category, CriticalActionCategory.desktopInput);
      expect(card.requiresApproval, isTrue);

      gate.resolve(card.id, ApprovalVerdict.approved);
      final result = await future;
      order.add('action_dispatched');

      // The one approval came before the one act, and never twice.
      expect(order, ['approval_requested', 'action_dispatched']);
      verifyOneApprovalBeforeAct(
        approvalDecisions: gate.auditTrail.length,
        dispatchedActs: backend.actCalls,
      );
      expect(result.executed, isTrue);
      expect(result.approvalId, card.id);

      // The audit trail records requested -> approved -> act, in that order.
      final rows = (await audit.list()).reversed.toList();
      final actRows =
          rows.where((r) => r.action.startsWith('desktop.act')).toList();
      expect(actRows.map((r) => r.action).toList(), <String>[
        DesktopAuditAction.actRequested,
        DesktopAuditAction.actApproved,
        DesktopAuditAction.act,
      ]);
    });

    test('a second commit asks again — approvals are never reused', () async {
      final first = desktop.act(commitAct, by: const Requester.harness('hermes'));
      final card1 = await nextCard();
      gate.resolve(card1.id, ApprovalVerdict.approved);
      await first;
      expect(backend.actCalls, 1);

      final second = desktop.act(commitAct, by: const Requester.harness('hermes'));
      final card2 = await nextCard();
      expect(card2.id, isNot(card1.id),
          reason: 'every act needs its own single approval');
      expect(backend.actCalls, 1, reason: 'the second act waits on its card');
      gate.resolve(card2.id, ApprovalVerdict.denied);
      expect((await second).executed, isFalse);
      expect(backend.actCalls, 1);
      expect(gate.auditTrail, hasLength(2),
          reason: 'two acts -> two decisions, never one shared approval');
    });
  });

  group('a denied approval stops the action and the commit', () {
    setUp(grantInput);

    test('deny -> no desktop input, no confirmed receipt, no CSV row',
        () async {
      final pngPath = await writeInvoicePng(dir);
      final books = BookkeepingService(
        storage: MemoryBookkeepingStorage(),
        reader: OcrEngineReceiptReader(OcrEngineService()),
      );
      await books.load();
      await books.importReceipts({'invoice.png': pngPath});
      final entry = books.entries.single;
      expect(entry.confirmed, isFalse);

      final future = desktop.act(commitAct, by: const Requester.harness('hermes'));
      final card = await nextCard();
      gate.resolve(card.id, ApprovalVerdict.denied, note: 'denied by user');
      final result = await future;

      verifyDeniedStops(
        dispatchedActs: backend.actCalls,
        committed: books.entries.single.confirmed,
      );
      expect(result.landing, ActLanding.refused);
      expect(result.reason, 'approval_denied');
      expect(books.confirmedCount, 0);
      expect(books.exportConfirmedCsv(), isNot(contains(vendor)),
          reason: 'a denied commit must not appear in the export');

      final rows = (await audit.list()).reversed.toList();
      final denied = rows.last;
      expect(denied.action, DesktopAuditAction.actDenied);
      expect(denied.authorizedBy, 'user');
      expect(denied.authorizationStatus, AgentAuditAuthorization.denied);
    });
  });

  group('the test catches a bypassed or ignored approval', () {
    test('a dispatched act with zero approvals is caught', () {
      expect(
        () => verifyOneApprovalBeforeAct(
          approvalDecisions: 0,
          dispatchedActs: 1,
        ),
        throwsA(isA<TestFailure>()),
      );
    });

    test('a denial that still dispatched the act is caught', () {
      expect(
        () => verifyDeniedStops(dispatchedActs: 1, committed: true),
        throwsA(isA<TestFailure>()),
      );
    });
  });
}
