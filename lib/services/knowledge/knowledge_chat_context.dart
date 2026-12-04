import '../cloud_egress.dart';
import 'knowledge_base_service.dart';

/// Why a turn went out without document passages, when the person asked for
/// them. Shown under the reply so the person knows what was and was not sent.
enum KnowledgeNotice {
  /// "Use my documents" is on, but the Cloud services switch is off and the
  /// app cannot verify that the agent's model runs on this device. No
  /// document text was sent.
  cloudConsentOff,

  /// Nothing in the permitted folders matched the question.
  noPassages,

  /// The local search failed. No document text was sent.
  unavailable,
}

/// One passage sent to the agent, as it is listed under the reply. Holds the
/// file name only, never the full path, because the reply (and its metadata)
/// is stored with the conversation.
class KnowledgeSource {
  const KnowledgeSource({
    required this.number,
    required this.fileName,
    required this.startOffset,
    required this.endOffset,
    this.pageNumber,
  });

  factory KnowledgeSource.fromJson(Map<dynamic, dynamic> json) =>
      KnowledgeSource(
        number: json['n'] as int,
        fileName: json['file'] as String,
        startOffset: json['start'] as int,
        endOffset: json['end'] as int,
        pageNumber: json['page'] as int?,
      );

  /// The `[n]` marker the agent was told to cite.
  final int number;
  final String fileName;

  /// Character offsets of the part of the file that was sent.
  final int startOffset;
  final int endOffset;

  /// Page in the source document the passage comes from, when the source has
  /// pages (a PDF). Null for sources without pages (text, markdown). Older
  /// metadata predates this field, so a missing JSON key reads back as null.
  final int? pageNumber;

  Map<String, Object> toJson() => {
        'n': number,
        'file': fileName,
        'start': startOffset,
        'end': endOffset,
        if (pageNumber case int p) 'page': p,
      };
}

/// The text to send to the agent for one user message, and what it contains.
class KnowledgeTurn {
  const KnowledgeTurn({
    required this.prompt,
    this.sources = const [],
    this.notice,
  });

  /// The user's message, unchanged.
  const KnowledgeTurn.plain(String message) : this(prompt: message);

  /// What is sent to the agent: the message, preceded by the document block
  /// when [sources] is not empty.
  final String prompt;

  /// The passages in [prompt]. Empty when no document text was sent.
  final List<KnowledgeSource> sources;
  final KnowledgeNotice? notice;
}

/// Builds the document block of a turn and reads it back (#1178).
///
/// The app does not run an agent loop: it only looks up passages in the local
/// index and puts a bounded block in front of the user's message. The agent
/// does the reasoning and is told to cite with `[n]`.
class KnowledgeChatContext {
  KnowledgeChatContext({
    required this.isEnabled,
    required this.cloudAllowed,
    required this.search,
    this.maxPassages = 4,
    this.maxPassageChars = 1000,
    this.maxTotalChars = 3500,
  });

  /// The "Use my documents" setting, read at each message. Off by default.
  final Future<bool> Function() isEnabled;

  /// The Cloud services switch, read at each message (see [CloudEgress]).
  final Future<bool> Function()? cloudAllowed;

  /// A local search of the permitted folders: no network, and no file
  /// outside the folders is read (it only reads the local index).
  final Future<List<KnowledgeSearchResult>> Function(String query, int limit)
      search;

  final int maxPassages;
  final int maxPassageChars;
  final int maxTotalChars;

  static const String blockStart = '<<documents>>';
  static const String blockEnd = '<<end documents>>';

  /// The turn to send for [message]. With the setting off this is [message]
  /// unchanged and no search runs. Any failure sends the message alone.
  Future<KnowledgeTurn> prepare(String message) async {
    try {
      if (!await isEnabled()) return KnowledgeTurn.plain(message);
      // A model whose location the app cannot verify counts as cloud: the
      // documents go only while the Cloud services switch is on.
      if (!await CloudEgress.consentAllows(cloudAllowed)) {
        return KnowledgeTurn(
          prompt: message,
          notice: KnowledgeNotice.cloudConsentOff,
        );
      }
      final hits = await search(message, maxPassages);
      return _build(message, hits);
    } catch (_) {
      return KnowledgeTurn(
        prompt: message,
        notice: KnowledgeNotice.unavailable,
      );
    }
  }

  KnowledgeTurn _build(String message, List<KnowledgeSearchResult> hits) {
    final sources = <KnowledgeSource>[];
    final passages = StringBuffer();
    var used = 0;
    for (final hit in hits) {
      if (sources.length >= maxPassages) break;
      var text = hit.text.trim();
      if (text.isEmpty) continue;
      final room = maxTotalChars - used;
      final cap = room < maxPassageChars ? room : maxPassageChars;
      if (cap < 100) break;
      var end = hit.endOffset;
      if (text.length > cap) {
        text = text.substring(0, cap);
        end = hit.startOffset + cap;
      }
      used += text.length;
      final n = sources.length + 1;
      final source = KnowledgeSource(
        number: n,
        fileName: fileNameOf(hit.filePath),
        startOffset: hit.startOffset,
        endOffset: end,
        pageNumber: hit.pageNumber,
      );
      sources.add(source);
      // The header is what the model reads. A page (PDF) is what the model is
      // asked to cite, so when the source has one we name the page and drop the
      // character range. A source without a page keeps the exact existing form
      // so the seam the previous tests pin is unchanged (#1427).
      final header = source.pageNumber != null
          ? '[$n] ${source.fileName}, p. ${source.pageNumber}'
          : '[$n] ${source.fileName}, '
              'characters ${source.startOffset}-${source.endOffset}';
      passages
        ..writeln(header)
        ..writeln(text)
        ..writeln();
    }
    if (sources.isEmpty) {
      return KnowledgeTurn(
        prompt: message,
        notice: KnowledgeNotice.noPassages,
      );
    }
    final prompt = StringBuffer()
      ..writeln(blockStart)
      ..writeln('Passages from documents the user allowed on this device, '
          'found for the message below. Use them only when they help. When '
          'you rely on a passage, cite it with its number in square '
          'brackets, like [1]. Never cite a number that is not listed. If '
          'they do not answer the message, say so.')
      ..writeln()
      ..write(passages)
      ..writeln(blockEnd)
      ..write(message);
    return KnowledgeTurn(prompt: prompt.toString(), sources: sources);
  }

  /// [text] without a leading document block. The agent keeps the turn as
  /// sent, so a transcript read back from it would otherwise show the block
  /// as the user's message.
  static String stripBlock(String text) {
    if (!text.startsWith('$blockStart\n')) return text;
    final marker = '\n$blockEnd\n';
    final end = text.indexOf(marker);
    if (end < 0) return text;
    return text.substring(end + marker.length);
  }

  /// The file name of [path], for either separator.
  static String fileNameOf(String path) {
    final i = path.lastIndexOf(RegExp(r'[\\/]'));
    return i < 0 ? path : path.substring(i + 1);
  }

  /// The numbers cited as `[n]` in [reply].
  static Set<int> citedNumbers(String reply) => {
        for (final m in RegExp(r'\[(\d{1,3})\](?!\()').allMatches(reply))
          int.parse(m.group(1)!),
      };
}
