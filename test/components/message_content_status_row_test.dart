import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/components/message_content.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/models/message.dart';

Message _msg({
  String content = '',
  bool streaming = true,
  bool running = false,
  List<Map<String, dynamic>> tools = const [],
}) {
  return Message.assistant(
    id: 'm1',
    content: content,
    model: 'hermes-agent',
    status: streaming ? MessageStatus.streaming : MessageStatus.sent,
    metadata: {
      'isAgentRunning': running,
      if (tools.isNotEmpty) 'tool_calls': tools,
    },
  );
}

Future<void> _pump(WidgetTester tester, Message m) {
  return tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(body: MessageContent(message: m)),
    ),
  );
}

void main() {
  const rowKey = ValueKey<String>('message-status-row');
  final toolRunning = <Map<String, dynamic>>[
    {'name': 'web_search', 'isCompleted': false},
  ];
  final toolDone = <Map<String, dynamic>>[
    {'name': 'web_search', 'isCompleted': true},
  ];

  testWidgets('status row keeps one height from thinking to content', (
    tester,
  ) async {
    double rowHeight() => tester.getSize(find.byKey(rowKey)).height;

    await _pump(tester, _msg());
    expect(find.byKey(rowKey), findsOneWidget);
    expect(find.text('Thinking…'), findsOneWidget);
    final thinking = rowHeight();

    await _pump(tester, _msg(running: true, tools: toolRunning));
    expect(find.byKey(rowKey), findsOneWidget);
    expect(find.text('web_search'), findsWidgets);
    expect(find.text('Thinking…'), findsNothing);
    expect(rowHeight(), thinking);

    await _pump(tester, _msg(tools: toolDone));
    expect(find.byKey(rowKey), findsOneWidget);
    expect(find.text('Thinking…'), findsOneWidget);
    expect(rowHeight(), thinking);

    await _pump(tester, _msg());
    expect(find.text('Thinking…'), findsOneWidget);
    expect(rowHeight(), thinking);

    await _pump(tester, _msg(content: 'Done', tools: toolDone));
    expect(find.byKey(rowKey), findsNothing);
    expect(find.text('Thinking…'), findsNothing);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('streaming bubble height is stable when the row is replaced', (
    tester,
  ) async {
    double height() => tester.getSize(find.byType(MessageContent)).height;
    await _pump(tester, _msg());
    final before = height();
    await _pump(tester, _msg(running: true, tools: toolRunning));
    expect(height(), before);
  });
}
