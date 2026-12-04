// Cited chat answers from permitted folders (#1178): the lookup is off by
// default, bounded, local, and never sends document text when the consent
// rules say no.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/agent_session/harness_event.dart';
import 'package:pistisai/services/knowledge/knowledge_chat_context.dart';
import 'package:pistisai/services/streaming_chat_service.dart';

class _NoHttp extends HttpOverrides {
  int created = 0;
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    created++;
    throw StateError('The document search must not create an HttpClient.');
  }
}

void main() {
  late Directory tmp;
  late Directory docs;
  late Directory sibling;
  late LocalBrain brain;
  late KnowledgeBaseService service;
  var searches = 0;

  setUp(() async {
    searches = 0;
    tmp = await Directory.systemTemp.createTemp('knowledge_chat_');
    docs = await Directory('${tmp.path}/docs').create();
    sibling = await Directory('${tmp.path}/docs-private').create();
    brain = LocalBrain.withExecutor(NativeDatabase.memory());
    service = KnowledgeBaseService(brain: brain);
  });

  tearDown(() async {
    await brain.close();
    await tmp.delete(recursive: true);
  });

  KnowledgeChatContext context({
    bool enabled = true,
    Future<bool> Function()? cloud,
    int maxPassages = 4,
    int maxPassageChars = 1000,
    int maxTotalChars = 3500,
  }) {
    return KnowledgeChatContext(
      isEnabled: () async => enabled,
      cloudAllowed: cloud ?? () async => true,
      maxPassages: maxPassages,
      maxPassageChars: maxPassageChars,
      maxTotalChars: maxTotalChars,
      search: (q, limit) async {
        searches++;
        return (await service.search(q, limit: limit)).results;
      },
    );
  }

  Future<void> indexDocs() async {
    await File('${docs.path}/offer.txt')
        .writeAsString('The quarterly invoice total is 4200 dollars.');
    await File('${sibling.path}/secret.txt')
        .writeAsString('The quarterly invoice secret is hidden.');
    expect(await service.addFolder(docs.path), KnowledgeAddResult.added);
    await service.indexAll();
  }

  test('setting off: no search, the message is sent unchanged', () async {
    await indexDocs();
    final turn =
        await context(enabled: false).prepare('what is the invoice total');
    expect(searches, 0);
    expect(turn.prompt, 'what is the invoice total');
    expect(turn.sources, isEmpty);
    expect(turn.notice, isNull);
  });

  test('setting on: only permitted-folder passages are sent, with tags',
      () async {
    await indexDocs();
    final turn =
        await context().prepare('what is the quarterly invoice total');
    expect(searches, 1);
    expect(turn.sources, hasLength(1));
    expect(turn.sources.single.fileName, 'offer.txt');
    expect(turn.prompt, contains('[1] offer.txt, characters 0-'));
    expect(turn.prompt, contains('4200 dollars'));
    expect(turn.prompt, isNot(contains('secret')));
    expect(turn.prompt, contains('cite it with its number'));
    expect(turn.prompt.endsWith('what is the quarterly invoice total'), isTrue);
    expect(turn.notice, isNull);
    // No path of the person's machine is put in the prompt.
    expect(turn.prompt, isNot(contains(tmp.path)));
  });

  test('the block is bounded by passage count, passage size and total size',
      () async {
    for (var i = 0; i < 8; i++) {
      await File('${docs.path}/f$i.txt')
          .writeAsString('invoice ${'word ' * 400}');
    }
    await service.addFolder(docs.path);
    await service.indexAll();
    final turn = await context(
      maxPassages: 3,
      maxPassageChars: 300,
      maxTotalChars: 700,
    ).prepare('invoice');
    expect(turn.sources.length, lessThanOrEqualTo(3));
    expect(turn.sources, isNotEmpty);
    final block = turn.prompt
        .substring(0, turn.prompt.indexOf(KnowledgeChatContext.blockEnd));
    // Passage text is at most 700 characters; the rest is tags and the
    // fixed instruction.
    expect(block.length, lessThan(700 + 700));
    for (final s in turn.sources) {
      expect(s.endOffset - s.startOffset, lessThanOrEqualTo(300));
    }
  });

  test('cloud consent off: no search, no document text, a notice', () async {
    await indexDocs();
    final turn = await context(cloud: () async => false)
        .prepare('what is the quarterly invoice total');
    expect(searches, 0);
    expect(turn.prompt, 'what is the quarterly invoice total');
    expect(turn.prompt, isNot(contains('4200')));
    expect(turn.sources, isEmpty);
    expect(turn.notice, KnowledgeNotice.cloudConsentOff);
  });

  test('an unreadable or missing consent switch fails closed', () async {
    await indexDocs();
    final thrown = await context(cloud: () async => throw StateError('x'))
        .prepare('quarterly invoice');
    expect(thrown.notice, KnowledgeNotice.cloudConsentOff);
    expect(thrown.sources, isEmpty);
    final missing = await KnowledgeChatContext(
      isEnabled: () async => true,
      cloudAllowed: null,
      search: (q, l) async {
        searches++;
        return const [];
      },
    ).prepare('quarterly invoice');
    expect(missing.notice, KnowledgeNotice.cloudConsentOff);
    expect(searches, 0);
  });

  test('no match and a failing search send the message alone with a notice',
      () async {
    await indexDocs();
    final none = await context().prepare('zebra');
    expect(none.prompt, 'zebra');
    expect(none.notice, KnowledgeNotice.noPassages);
    final failing = await KnowledgeChatContext(
      isEnabled: () async => true,
      cloudAllowed: () async => true,
      search: (q, l) async => throw StateError('db'),
    ).prepare('zebra');
    expect(failing.prompt, 'zebra');
    expect(failing.notice, KnowledgeNotice.unavailable);
  });

  test('the keyword search creates no HttpClient', () async {
    await indexDocs();
    final overrides = _NoHttp();
    final turn = await HttpOverrides.runWithHttpOverrides(
      () => context().prepare('quarterly invoice'),
      overrides,
    );
    expect(overrides.created, 0);
    expect(turn.sources, hasLength(1));
  });

  test('stripBlock gives back the message the person typed', () async {
    await indexDocs();
    final turn = await context().prepare('quarterly invoice');
    expect(KnowledgeChatContext.stripBlock(turn.prompt), 'quarterly invoice');
    expect(KnowledgeChatContext.stripBlock('plain message'), 'plain message');
  });

  test('a transcript row with the block reads back as the typed message',
      () async {
    await indexDocs();
    final turn = await context().prepare('quarterly invoice');
    final row = messageFromHarness(
      HarnessMessage(
        id: 'h1',
        role: HarnessRole.user,
        content: turn.prompt,
        createdAt: DateTime.now().toUtc(),
      ),
      'hermes',
    );
    expect(row.content, 'quarterly invoice');
  });

  test('citedNumbers reads [n] markers and ignores markdown links', () {
    expect(
      KnowledgeChatContext.citedNumbers(
          'Total is 4200 [1]. See also [3] and [link](x) [2](y).'),
      {1, 3},
    );
  });

  test('a paginated chunk propagates its page number to the source (#1427)',
      () async {
    await indexDocs();
    // Inject a single paginated hit into the context's search, so we can
    // observe the source built from it without depending on real PDFs.
    KnowledgeChatContext paged() => KnowledgeChatContext(
          isEnabled: () async => true,
          cloudAllowed: () async => true,
          search: (q, limit) async => const [
            KnowledgeSearchResult(
              text: 'The quarterly invoice total is 4200 dollars.',
              filePath: '/docs/rapport.pdf',
              chunkIndex: 0,
              startOffset: 0,
              endOffset: 44,
              score: 1,
              pageNumber: 4,
            ),
          ],
        );
    final turn = await paged().prepare('quarterly invoice');
    expect(turn.sources, hasLength(1));
    expect(turn.sources.single.pageNumber, 4);
    expect(turn.sources.single.fileName, 'rapport.pdf');
  });

  test('a non-paginated chunk leaves pageNumber null on the source (#1427)',
      () async {
    await indexDocs();
    final turn = await context().prepare('what is the quarterly invoice total');
    expect(turn.sources, hasLength(1));
    expect(turn.sources.single.pageNumber, isNull);
  });

  test('a source with a page number keeps it through the JSON round trip',
      () {
    const source = KnowledgeSource(
      number: 1,
      fileName: 'rapport.pdf',
      startOffset: 1200,
      endOffset: 1800,
      pageNumber: 7,
    );
    final back = KnowledgeSource.fromJson(source.toJson());
    expect(back.pageNumber, 7);
    expect(back.fileName, 'rapport.pdf');
  });

  test('a source without a page number omits the field in JSON (#1427)', () {
    const source = KnowledgeSource(
      number: 1,
      fileName: 'notes.md',
      startOffset: 0,
      endOffset: 40,
    );
    final json = source.toJson();
    expect(json.containsKey('page'), isFalse);
    final back = KnowledgeSource.fromJson(json);
    expect(back.pageNumber, isNull);
  });
}
