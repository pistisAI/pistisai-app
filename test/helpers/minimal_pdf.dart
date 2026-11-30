import 'dart:convert';
import 'dart:typed_data';

/// Builds a tiny valid PDF in memory, so tests need no binary fixture.
///
/// Each entry of [pageTexts] is one page. A null entry is a page that draws a
/// filled rectangle but has no text object at all, like a scanned page whose
/// content is only an image. Text is ASCII (standard Helvetica font).
Uint8List buildMinimalPdf(List<String?> pageTexts) {
  final objects = <int, String>{};
  final pageIds = <int>[];
  // 1 = catalog, 2 = pages, 3 = font; pages and contents follow.
  var next = 4;
  for (final text in pageTexts) {
    final pageId = next++;
    final contentId = next++;
    pageIds.add(pageId);
    final stream = text == null
        ? '0.5 g 50 50 400 600 re f'
        : 'BT /F1 18 Tf 72 700 Td (${_escape(text)}) Tj ET';
    objects[contentId] =
        '<< /Length ${stream.length} >>\nstream\n$stream\nendstream';
    objects[pageId] =
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] '
        '/Resources << /Font << /F1 3 0 R >> >> /Contents $contentId 0 R >>';
  }
  objects[1] = '<< /Type /Catalog /Pages 2 0 R >>';
  objects[2] =
      '<< /Type /Pages /Kids [${pageIds.map((i) => '$i 0 R').join(' ')}]'
      ' /Count ${pageIds.length} >>';
  objects[3] = '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>';

  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int, int>{};
  final maxId = next - 1;
  for (var id = 1; id <= maxId; id++) {
    offsets[id] = out.length;
    out.write('$id 0 obj\n${objects[id]}\nendobj\n');
  }
  final xrefAt = out.length;
  out.write('xref\n0 ${maxId + 1}\n0000000000 65535 f \n');
  for (var id = 1; id <= maxId; id++) {
    out.write('${offsets[id].toString().padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${maxId + 1} /Root 1 0 R >>\n'
    'startxref\n$xrefAt\n%%EOF\n',
  );
  return Uint8List.fromList(latin1.encode(out.toString()));
}

String _escape(String s) =>
    s.replaceAll(r'\', r'\\').replaceAll('(', r'\(').replaceAll(')', r'\)');
