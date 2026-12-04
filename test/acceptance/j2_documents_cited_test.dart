// Journey J2 acceptance, headless (#1333): an answer over the person's own
// documents cites the exact file and location each claim comes from.
//
// This file is the automatable half of the journey. The other half — an actual
// model producing the reply through a real Hermes runtime — is a human-only
// witnessed run (integration_test/acceptance + acceptance-real-hermes.yml);
// no model output is invented here.
//
// What is real: ingestion (writing real files into a permitted folder and
// indexing them through KnowledgeBaseService), retrieval
// (KnowledgeBaseService.search), the prompt and source tags the app sends the
// model (KnowledgeChatContext.prepare), and citation extraction
// (KnowledgeChatContext.citedNumbers). What is not real: the model's reply
// string, which a deterministic stand-in produces by citing `[n]` markers.
//
// The journey is specified as "cited to file and page". A PDF source carries
// a page number (#1427); the prompt header names the page so the model can
// cite it, and the source's pageNumber is what the user sees under the
// reply. Text and markdown sources have no pages — they keep the
// character-range header so the seam previous tests pin is unchanged.
// Every `[n]` in the answer still resolves to a real file whose cited
// range contains the text the retrieval actually returned. A citation that
// fails to resolve fails the test, including a citation whose page is
// missing or wrong.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/knowledge/knowledge_chat_context.dart';

import '../helpers/minimal_pdf.dart';

/// Collapses runs of whitespace so offsets survive the `.trim()` the chat
/// context applies to passages on their way into the prompt.
String _normalize(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Verifies that every `[n]` citation in [reply] resolves, and fails the test
/// on the first one that does not. For each cited number it checks that:
///
///  1. the number was actually sent as a source (a marker the model invented
///     is never shown as a source);
///  2. the source names a file that still exists on disk;
///  3. its character range lies inside that file (the cited location exists);
///  4. its range matches a piece the retrieval returned for this turn;
///  5. the retrieval's own text sits exactly at its claimed character range of
///     that file — so the claim the citation makes is backed by file bytes.
void verifyCitations({
  required String reply,
  required List<KnowledgeSource> sources,
  required List<KnowledgeSearchResult> hits,
}) {
  final cited = KnowledgeChatContext.citedNumbers(reply);
  expect(cited, isNotEmpty, reason: 'the answer cites nothing');
  final sent = {for (final s in sources) s.number};
  for (final n in cited) {
    if (!sent.contains(n)) {
      fail('citation [$n] was never sent as a source');
    }
    final source = sources.firstWhere((s) => s.number == n);
    final matches = hits
        .where((h) =>
            KnowledgeChatContext.fileNameOf(h.filePath) == source.fileName &&
            h.startOffset == source.startOffset)
        .toList();
    if (matches.isEmpty) {
      fail('citation [$n] names ${source.fileName} at characters '
          '${source.startOffset}-${source.endOffset}, but nothing was '
          'retrieved there for this turn');
    }
    final passage = matches.first;
    final file = File(passage.filePath);
    expect(
      file.existsSync(),
      isTrue,
      reason: 'citation [$n] names a file that does not exist: '
          '${passage.filePath}',
    );
    final content = file.readAsStringSync();
    expect(
      source.startOffset >= 0 && source.endOffset <= content.length,
      isTrue,
      reason: 'citation [$n] characters ${source.startOffset}-'
          '${source.endOffset} of ${source.fileName} is outside the file '
          '(${content.length} characters): the cited location does not exist',
    );
    expect(
      source.endOffset <= passage.endOffset,
      isTrue,
      reason: 'citation [$n] range ${source.startOffset}-${source.endOffset} '
          'runs past the retrieved passage (ends at ${passage.endOffset})',
    );
    expect(
      _normalize(content.substring(passage.startOffset, passage.endOffset)),
      equals(_normalize(passage.text)),
      reason: 'the retrieval returned text that does not match '
          '${passage.filePath} at characters '
          '${passage.startOffset}-${passage.endOffset}',
    );
  }
}

void main() {
  late Directory tmp;
  late Directory docs;
  late LocalBrain brain;
  late KnowledgeBaseService service;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('j2_acceptance_');
    docs = await Directory('${tmp.path}/docs').create();
    brain = LocalBrain.withExecutor(NativeDatabase.memory());
    service = KnowledgeBaseService(brain: brain);
  });

  tearDown(() async {
    await brain.close();
    await tmp.delete(recursive: true);
  });

  /// Real ingestion: permitted folder, real files, real index.
  Future<void> indexDocs() async {
    // A neutral preamble pushes the lease clause to a non-zero character
    // offset, so the citation is a real location, not "characters 0-N" of a
    // one-liner. The filler words are chosen so they never match the question,
    // which keeps retrieval to exactly the two claimed passages.
    final filler = List.filled(50, 'alpha beta gamma delta.').join('\n');
    await File('${docs.path}/leases.md').writeAsString(
      '$filler\n\nThe quarterly rent is nine hundred dollars.\n',
    );
    await File('${docs.path}/invoices.txt')
        .writeAsString('red blue green.\nThe invoice total is 4200 dollars.\n');
    expect(await service.addFolder(docs.path), KnowledgeAddResult.added);
    final report = await service.indexAll();
    expect(report.indexed, 2);
  }

  KnowledgeChatContext chatContext() => KnowledgeChatContext(
        isEnabled: () async => true,
        cloudAllowed: () async => true,
        search: (query, limit) async =>
            (await service.search(query, limit: limit)).results,
      );

  test(
      'an answer that cites its sources resolves every citation to a real '
      'file and a range that holds the claimed text', () async {
    await indexDocs();
    const question = 'What is the quarterly rent and the invoice total?';

    final turn = await chatContext().prepare(question);
    expect(turn.notice, isNull);
    expect(turn.sources, hasLength(2));

    // The real prompt carries the source tags and the exact passage text.
    expect(turn.prompt, contains(KnowledgeChatContext.blockStart));
    expect(turn.prompt, contains(KnowledgeChatContext.blockEnd));
    expect(turn.prompt, contains('[1] '));
    expect(turn.prompt, contains('characters '));
    expect(turn.prompt, contains('nine hundred dollars'));
    expect(turn.prompt, contains('4200 dollars'));
    expect(KnowledgeChatContext.stripBlock(turn.prompt), question);

    final hits = (await service.search(question, limit: 4)).results;
    expect(hits, hasLength(2));
    expect(
      hits.map((h) => KnowledgeChatContext.fileNameOf(h.filePath)).toSet(),
      {'leases.md', 'invoices.txt'},
    );

    // Deterministic stand-in for the model's reply: it cites both sources.
    // The wording is the model's, so it is the one thing not exercised here;
    // citation extraction and resolution are the real code.
    final answer = 'The lease and invoice figures are in the documents '
        '[1] and [2].';
    final cited = KnowledgeChatContext.citedNumbers(answer);
    expect(cited, {1, 2});

    // The citations together name both of the documents that were retrieved.
    final citedFiles = <String>{
      for (final n in cited)
        turn.sources.firstWhere((s) => s.number == n).fileName,
    };
    expect(citedFiles, {'leases.md', 'invoices.txt'});

    verifyCitations(reply: answer, sources: turn.sources, hits: hits);
  });

  test('a source survives its metadata round-trip with the offsets intact',
      () async {
    const source = KnowledgeSource(
      number: 2,
      fileName: 'leases.md',
      startOffset: 412,
      endOffset: 471,
    );
    final back = KnowledgeSource.fromJson(source.toJson());
    expect(back.number, source.number);
    expect(back.fileName, source.fileName);
    expect(back.startOffset, source.startOffset);
    expect(back.endOffset, source.endOffset);
  });

  group('a citation that fails to resolve fails the test', () {
    late List<KnowledgeSearchResult> hits;
    late List<KnowledgeSource> sources;

    setUp(() async {
      await indexDocs();
      const question = 'What is the quarterly rent and the invoice total?';
      hits = (await service.search(question, limit: 4)).results;
      final turn = await chatContext().prepare(question);
      sources = turn.sources;
    });

    test('a marker that was never sent', () {
      expect(
        () => verifyCitations(
          reply: 'Nothing here [7].',
          sources: sources,
          hits: hits,
        ),
        throwsA(isA<TestFailure>()),
      );
    });

    test('a citation that names a file that was never retrieved', () {
      expect(
        () => verifyCitations(
          reply: 'See the offer [1].',
          sources: [
            const KnowledgeSource(
              number: 1,
              fileName: 'offer.docx',
              startOffset: 0,
              endOffset: 10,
            ),
          ],
          hits: hits,
        ),
        throwsA(isA<TestFailure>()),
      );
    });

    test('a citation whose location does not exist in the file (a "page" past '
        'the end)', () {
      final broken = [
        for (final s in sources)
          s.number == 1
              ? KnowledgeSource(
                  number: s.number,
                  fileName: s.fileName,
                  startOffset: 99999,
                  endOffset: 100000,
                )
              : s,
      ];
      expect(
        () => verifyCitations(
          reply: 'The answer [1].',
          sources: broken,
          hits: hits,
        ),
        throwsA(isA<TestFailure>()),
      );
    });

    test('a citation whose range runs past the retrieved passage', () {
      final first = sources.first;
      final broken = [
        KnowledgeSource(
          number: first.number,
          fileName: first.fileName,
          startOffset: first.startOffset,
          endOffset: first.endOffset + 500,
        ),
        ...sources.where((s) => s.number != first.number),
      ];
      expect(
        () => verifyCitations(
          reply: 'The answer [1].',
          sources: broken,
          hits: hits,
        ),
        throwsA(isA<TestFailure>()),
      );
    });
  });

  test(
      'a paginated PDF answer cites the right page in the prompt and '
      'resolves to that page (#1427)', () async {
    // The PDF has a known page layout: a short cover (page 1) and a longer
    // body (page 2) carrying the only occurrence of the marker word. The
    // page-2 attribution must survive ingestion and reach the prompt the
    // model sees; if it does not, this test fails — that is the regression
    // guard the acceptance criteria ask for. The PDF-aware assertions
    // below replace the plaintext-only verifyCitations helper used for
    // the text/markdown sources elsewhere in this file.
    await File('${docs.path}/report.pdf').writeAsBytes(
      buildMinimalPdf([
        'Cover page. Pricing summary follows on the next page.',
        'Quarterly rent nine hundred dollars. The invoice total is 4200.',
      ]),
    );
    expect(await service.addFolder(docs.path), KnowledgeAddResult.added);
    final report = await service.indexAll();
    expect(report.indexed, 1);

    const question = 'What is the quarterly rent and the invoice total?';
    final turn = await chatContext().prepare(question);
    expect(turn.notice, isNull);
    expect(turn.sources, hasLength(1));

    // The single source is the PDF on page 2. The prompt the model reads
    // names the page (not a character range, which only the user sees
    // under the reply); the source carries the page the answer must cite.
    // All three assertions below fail when the page attribution is dropped
    // (pageNumber null, prompt missing `p. 2`, prompt containing the old
    // `characters N-M` header), so the journey "cited to file and page"
    // cannot be silently regressed.
    final source = turn.sources.single;
    expect(source.fileName, 'report.pdf');
    expect(
      source.pageNumber,
      isNotNull,
      reason: 'a PDF source must carry the page it was indexed from '
          'so the model can cite it (#1427)',
    );
    expect(source.pageNumber, 2);
    expect(
      turn.prompt,
      contains('[1] report.pdf, p. 2'),
      reason: 'the model-facing header names the page the citation '
          'should use, not a character range',
    );
    expect(
      turn.prompt,
      isNot(contains('characters ')),
      reason: 'a paginated source drops the character range from the '
          'model-facing header — the page replaces it',
    );

    // Round-trip through toJson/fromJson — what gets stored on the message
    // metadata the user sees under the reply, and what the witness can
    // check. The page must survive.
    final back = KnowledgeSource.fromJson(source.toJson());
    expect(back.pageNumber, 2);
    expect(back.fileName, source.fileName);

    // The retrieval hit (the chunk the model would be quoting) must point
    // at the same page, and its text must be the page-2 content the model
    // is being asked to cite. A page-attribution regression shows up
    // here as a hit on the wrong page.
    final hits = (await service.search(question, limit: 4)).results;
    expect(hits, hasLength(1));
    expect(hits.single.pageNumber, 2);
    expect(
      hits.single.text,
      contains('Quarterly rent nine hundred dollars'),
      reason: 'the search hit must carry the page-2 content the citation '
          'points at',
    );
  });
}
