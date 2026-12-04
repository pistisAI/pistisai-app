// The source list under a reply (#1178): sources are those recorded when the
// turn was sent, and [n] markers in the reply are mapped to them.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/models/message.dart';
import 'package:pistisai/services/knowledge/knowledge_chat_context.dart';
import 'package:pistisai/widgets/chat/knowledge_sources.dart';

Widget _host(Message message, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: KnowledgeSources(message: message)),
  );
}

Message _reply(String text, {List<KnowledgeSource>? sources, String? notice}) {
  return Message.assistant(
    content: text,
    model: 'm',
    metadata: {
      if (sources != null)
        'knowledge_sources': [for (final s in sources) s.toJson()],
      'knowledge_notice': ?notice,
    },
  );
}

const _a = KnowledgeSource(
    number: 1, fileName: 'offer.txt', startOffset: 0, endOffset: 120);
const _b = KnowledgeSource(
    number: 2, fileName: 'notes.md', startOffset: 40, endOffset: 300);
const _paged = KnowledgeSource(
    number: 1,
    fileName: 'rapport.pdf',
    startOffset: 1500,
    endOffset: 2200,
    pageNumber: 4);

void main() {
  testWidgets('lists each source sent and marks which [n] the reply uses',
      (tester) async {
    await tester.pumpWidget(
        _host(_reply('The total is 4200 [1].', sources: [_a, _b])));
    expect(find.text('Sources sent with this message'), findsOneWidget);
    expect(
      find.text('[1] offer.txt, characters 0-120 (cited in the reply)'),
      findsOneWidget,
    );
    expect(
      find.text('[2] notes.md, characters 40-300 (sent, not cited)'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('knowledge-unknown-markers')),
        findsNothing);
  });

  testWidgets('a marker that was not sent is never shown as a source',
      (tester) async {
    await tester.pumpWidget(
        _host(_reply('See [1] and [4].', sources: [_a])));
    expect(find.byKey(const ValueKey('knowledge-source-4')), findsNothing);
    expect(find.textContaining('[4]'), findsOneWidget);
    expect(
      find.text('The reply mentions [4], which were not among the passages '
          'sent.'),
      findsOneWidget,
    );
  });

  testWidgets('shows why no document text was sent', (tester) async {
    await tester.pumpWidget(
        _host(_reply('Hello', notice: KnowledgeNotice.cloudConsentOff.name)));
    expect(find.byKey(const ValueKey('knowledge-notice')), findsOneWidget);
    expect(find.textContaining('no document text was sent'), findsOneWidget);
    expect(find.text('Sources sent with this message'), findsNothing);
  });

  testWidgets('a reply without knowledge metadata shows nothing',
      (tester) async {
    await tester.pumpWidget(_host(_reply('Hello [1]')));
    expect(find.byKey(const ValueKey('knowledge-sources')), findsNothing);
    expect(find.byKey(const ValueKey('knowledge-notice')), findsNothing);
  });

  testWidgets('renders in French', (tester) async {
    await tester.pumpWidget(_host(_reply('Total [1].', sources: [_a]),
        locale: const Locale('fr')));
    expect(find.text('Sources envoyées avec ce message'), findsOneWidget);
    expect(
      find.text('[1] offer.txt, caractères 0-120 (citée dans la réponse)'),
      findsOneWidget,
    );
  });

  test('sources survive the message JSON round trip', () {
    final json = _reply('x [1]', sources: [_a]).toJson();
    final back = Message.fromJson(json);
    final sources = KnowledgeSources.sourcesOf(back);
    expect(sources.single.fileName, 'offer.txt');
    expect(sources.single.endOffset, 120);
  });

  testWidgets('a paginated source renders the page, not the character range',
      (tester) async {
    await tester.pumpWidget(
        _host(_reply('The section is on [1].', sources: [_paged])));
    expect(
      find.text('[1] rapport.pdf, p. 4 (cited in the reply)'),
      findsOneWidget,
    );
    expect(find.textContaining('characters'), findsNothing);
  });

  testWidgets('a non-paginated source renders exactly as today (#1427)',
      (tester) async {
    await tester
        .pumpWidget(_host(_reply('The total is 4200 [1].', sources: [_a])));
    expect(
      find.text('[1] offer.txt, characters 0-120 (cited in the reply)'),
      findsOneWidget,
    );
    expect(find.textContaining('p. '), findsNothing);
  });

  testWidgets('a paginated source renders in French', (tester) async {
    await tester.pumpWidget(
        _host(_reply('La section est [1].', sources: [_paged]),
            locale: const Locale('fr')));
    expect(
      find.text('[1] rapport.pdf, p. 4 (citée dans la réponse)'),
      findsOneWidget,
    );
  });

  test('a paginated source keeps the page number through the JSON round trip',
      () {
    final json = _reply('x [1]', sources: [_paged]).toJson();
    final back = Message.fromJson(json);
    final sources = KnowledgeSources.sourcesOf(back);
    expect(sources.single.fileName, 'rapport.pdf');
    expect(sources.single.pageNumber, 4);
  });
}
