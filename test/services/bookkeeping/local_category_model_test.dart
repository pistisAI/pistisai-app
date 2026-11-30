// Category suggestions from a local model: loopback only, validated, and
// always backed by the keyword rules. Everything here is faked; no real model
// or network is used.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_entry.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_service.dart';
import 'package:pistisai/services/bookkeeping/chart_of_accounts.dart';
import 'package:pistisai/services/bookkeeping/local_category_model.dart';
import 'package:pistisai/services/cloud_outbound_policy.dart';
import 'package:pistisai/services/hardware/local_model_capability.dart';
import 'package:pistisai/services/hardware/local_model_harness.dart';

// "Staples" matches the office-supplies keyword rule (5100).
const String _csv = 'Date,Description,Debit,Credit\n'
    '2026-11-01,Staples Store,20.00,\n';

class FakeModel implements LocalCategoryModel {
  FakeModel({this.available = true, this.answer, this.throwOnComplete = false});
  final bool available;
  final String? Function(String prompt)? answer;
  final bool throwOnComplete;
  int availabilityChecks = 0;
  int completions = 0;
  int running = 0;
  int maxRunning = 0;
  final List<String> prompts = <String>[];

  @override
  Future<bool> isAvailable() async {
    availabilityChecks++;
    return available;
  }

  @override
  Future<String?> complete(String prompt) async {
    completions++;
    running++;
    if (running > maxRunning) maxRunning = running;
    prompts.add(prompt);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    running--;
    if (throwOnComplete) throw StateError('model failed');
    return answer?.call(prompt);
  }
}

BookkeepingService make(LocalCategoryModel? model) => BookkeepingService(
      storage: MemoryBookkeepingStorage(),
      categoryModel: model,
      now: () => DateTime(2026, 11, 30),
    );

Future<BookkeepingEntry> importOne(LocalCategoryModel? model) async {
  final s = make(model);
  await s.load();
  await s.importBankCsv('bank.csv', _csv);
  return s.entries.single;
}

LocalModelHarnessDetection ollamaAt(String base) => LocalModelHarnessDetection(
      kind: LocalModelHarnessKind.ollama,
      baseUrl: base,
    );

/// Answers like a small Ollama; records every request URI.
http.Client fakeOllama(
  List<Uri> seen, {
  String code = '5200',
  Duration delay = Duration.zero,
}) =>
    MockClient((http.Request r) async {
      seen.add(r.url);
      if (r.url.path == '/api/ps') {
        return http.Response(jsonEncode({'models': []}), 200);
      }
      if (r.url.path == '/api/tags') {
        return http.Response(
            jsonEncode({
              'models': [
                {'name': 'nomic-embed-text'},
                {'name': 'tiny-model:latest'},
              ]
            }),
            200);
      }
      if (r.url.path == '/api/chat') {
        await Future<void>.delayed(delay);
        return http.Response(
            jsonEncode({
              'message': {'role': 'assistant', 'content': code}
            }),
            200);
      }
      return http.Response('', 404);
    });

class _CountingOverrides extends HttpOverrides {
  _CountingOverrides(this.onCreate);
  final void Function() onCreate;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    onCreate();
    return super.createHttpClient(context);
  }
}

void main() {
  group('service with a local model', () {
    test('a valid code is used and labelled as the local model', () async {
      final model = FakeModel(answer: (_) => '5200');
      final e = await importOne(model);
      expect(e.accountCode, '5200'); // rules alone would say 5100
      expect(e.categorySuggested, isTrue);
      expect(e.categorySource, CategorySource.localModel);
      expect(model.prompts.single, contains('Staples Store'));
      expect(model.prompts.single, contains('20.00'));
      expect(model.prompts.single, contains('5200: Meals and entertainment'));
    });

    test('an invalid code falls back to the keyword rule', () async {
      for (final String? bad in <String?>[
        '9999',
        'Office supplies',
        '5200 because it is food',
        '',
      ]) {
        final e = await importOne(FakeModel(answer: (_) => bad));
        expect(e.accountCode, '5100', reason: '$bad');
        expect(e.categorySource, CategorySource.rules, reason: '$bad');
      }
    });

    test('an error or no answer falls back to the keyword rule', () async {
      final none = await importOne(FakeModel(answer: (_) => null));
      expect(none.accountCode, '5100');
      expect(none.categorySource, CategorySource.rules);
      final thrown = await importOne(FakeModel(throwOnComplete: true));
      expect(thrown.accountCode, '5100');
      expect(thrown.categorySource, CategorySource.rules);
    });

    test('no local model means keyword rules and no completion call', () async {
      final model = FakeModel(available: false, answer: (_) => '5200');
      final e = await importOne(model);
      expect(e.accountCode, '5100');
      expect(e.categorySource, CategorySource.rules);
      expect(model.completions, 0);
      final plain = await importOne(null);
      expect(plain.categorySource, CategorySource.rules);
    });

    test('an uncategorised draft stays uncategorised without a guess',
        () async {
      final s = make(FakeModel(answer: (_) => 'nope'));
      await s.load();
      await s.importBankCsv(
          'b.csv', 'Date,Description,Debit,Credit\n2026-11-02,Zzz,5.00,\n');
      expect(s.entries.single.accountCode, isNull);
      expect(s.entries.single.categorySuggested, isFalse);
    });

    test('drafts go to the model one at a time and a failure stops the batch',
        () async {
      final rows = StringBuffer('Date,Description,Debit,Credit\n');
      for (int i = 1; i <= 10; i++) {
        rows.writeln('2026-11-${i.toString().padLeft(2, '0')},Vendor $i,'
            '$i.00,');
      }
      final ok = FakeModel(answer: (_) => '6900');
      final s = make(ok);
      await s.load();
      await s.importBankCsv('b.csv', rows.toString());
      expect(s.entries, hasLength(10));
      expect(ok.completions, 10);
      expect(ok.maxRunning, 1);
      expect(ok.availabilityChecks, 1);
      expect(s.entries.every((e) => e.accountCode == '6900'), isTrue);

      final broken = FakeModel(answer: (_) => null);
      final s2 = make(broken);
      await s2.load();
      await s2.importBankCsv('b.csv', rows.toString());
      expect(s2.entries, hasLength(10));
      expect(broken.completions, 1);
    });

    test('editing un-confirms and the source survives a reload', () async {
      final storage = MemoryBookkeepingStorage();
      final s = BookkeepingService(
        storage: storage,
        categoryModel: FakeModel(answer: (_) => '5200'),
        now: () => DateTime(2026, 11, 30),
      );
      await s.load();
      await s.importBankCsv('bank.csv', _csv);
      final id = s.entries.single.id;
      expect(await s.confirm(id), isTrue);
      expect(s.entries.single.categorySuggested, isFalse);
      await s.updateEntry(s.entries.single.copyWith(payee: 'Other'));
      expect(s.entries.single.confirmed, isFalse);
      expect(s.exportConfirmedCsv().contains('Other'), isFalse);

      final again = BookkeepingService(storage: storage);
      await again.load();
      expect(again.entries.single.categorySource, CategorySource.localModel);
    });
  });

  group('answer parsing', () {
    final accounts = defaultChartOfAccounts();
    test('accepts only a whole existing code', () {
      expect(parseCategoryAnswer('5100', accounts)?.code, '5100');
      expect(parseCategoryAnswer(' "5100".\n', accounts)?.code, '5100');
      expect(parseCategoryAnswer('51', accounts), isNull);
      expect(parseCategoryAnswer('5100, 5200', accounts), isNull);
      expect(parseCategoryAnswer(null, accounts), isNull);
    });
  });

  group('LoopbackCategoryModel', () {
    test('asks the detected loopback Ollama and uses its answer', () async {
      final seen = <Uri>[];
      final model = LoopbackCategoryModel(
        client: fakeOllama(seen),
        detect: () async => ollamaAt('http://127.0.0.1:11434'),
      );
      final e = await importOne(model);
      expect(e.accountCode, '5200');
      expect(e.categorySource, CategorySource.localModel);
      expect(seen.map((u) => u.path), contains('/api/chat'));
      expect(seen.every((u) => u.host == '127.0.0.1'), isTrue);
    });

    test('a timeout falls back to the keyword rule', () async {
      final model = LoopbackCategoryModel(
        client: fakeOllama(<Uri>[], delay: const Duration(milliseconds: 400)),
        detect: () async => ollamaAt('http://127.0.0.1:11434'),
        timeout: const Duration(milliseconds: 40),
      );
      final e = await importOne(model);
      expect(e.accountCode, '5100');
      expect(e.categorySource, CategorySource.rules);
    });

    test('an HTTP error or an invalid code falls back', () async {
      final err = LoopbackCategoryModel(
        client: MockClient((r) async => r.url.path == '/api/tags'
            ? http.Response(
                jsonEncode({
                  'models': [
                    {'name': 'm'}
                  ]
                }),
                200)
            : http.Response('boom', 500)),
        detect: () async => ollamaAt('http://localhost:11434'),
      );
      expect((await importOne(err)).categorySource, CategorySource.rules);
      final bad = LoopbackCategoryModel(
        client: fakeOllama(<Uri>[], code: 'Sure! 5200'),
        detect: () async => ollamaAt('http://[::1]:11434'),
      );
      expect((await importOne(bad)).categorySource, CategorySource.rules);
    });

    test('no provider detected means no request and keyword rules', () async {
      final seen = <Uri>[];
      final model = LoopbackCategoryModel(
        client: fakeOllama(seen),
        detect: () async => const LocalModelHarnessDetection(
          kind: LocalModelHarnessKind.unknown,
        ),
      );
      final e = await importOne(model);
      expect(e.categorySource, CategorySource.rules);
      expect(seen, isEmpty);
    });

    test('a non-loopback endpoint makes zero HTTP calls', () async {
      int clients = 0;
      final seen = <Uri>[];
      for (final String base in <String>[
        'http://192.0.2.10:11434',
        'http://models.example.com:11434',
        'https://example.com',
        'http://127.0.0.1.example.com:11434',
      ]) {
        await HttpOverrides.runWithHttpOverrides(() async {
          final model = LoopbackCategoryModel(
            client: fakeOllama(seen),
            detect: () async => ollamaAt(base),
          );
          final e = await importOne(model);
          expect(e.categorySource, CategorySource.rules, reason: base);
        }, _CountingOverrides(() => clients++));
      }
      expect(seen, isEmpty);
      expect(clients, 0);
    });

    test('no cloud provider is called even with cloud consent on', () async {
      // Consent on: cloud adapters could be registered elsewhere in the app.
      expect(
        CloudOutboundPolicy.selectCloudProviders(
          consentGranted: true,
          glmKey: 'k',
          geminiKey: 'k',
          kimiKey: 'k',
        ),
        isNotEmpty,
      );
      int clients = 0;
      final seen = <Uri>[];
      await HttpOverrides.runWithHttpOverrides(() async {
        final s = make(LoopbackCategoryModel(
          client: fakeOllama(seen),
          detect: () async => ollamaAt('http://127.0.0.1:11434'),
        ));
        await s.load();
        await s.importBankCsv('bank.csv', _csv);
      }, _CountingOverrides(() => clients++));
      expect(seen, isNotEmpty);
      expect(seen.every((u) => u.host == '127.0.0.1'), isTrue);
      expect(clients, 0);

      // A cloud-hosted detection result is refused the same way.
      final cloudSeen = <Uri>[];
      final e = await importOne(LoopbackCategoryModel(
        client: fakeOllama(cloudSeen),
        detect: () async => ollamaAt('https://api.example.com'),
      ));
      expect(cloudSeen, isEmpty);
      expect(e.categorySource, CategorySource.rules);
    });
  });
}
