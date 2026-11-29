import 'bookkeeping_draft.dart';

/// Header language for the CSV export.
enum BookkeepingCsvLocale { en, fr }

/// Serializes [BookkeepingDraft]s to RFC 4180 CSV. Pure function, no I/O:
/// the caller decides where the text is saved. Nothing is posted or sent.
class BookkeepingCsvExporter {
  const BookkeepingCsvExporter();

  static const List<String> headersEn = <String>[
    'Date',
    'Payee',
    'Category',
    'Subtotal',
    'GST',
    'QST',
    'Total',
    'Currency',
    'Reference',
  ];

  static const List<String> headersFr = <String>[
    'Date',
    'Fournisseur',
    'Catégorie',
    'Sous-total',
    'TPS',
    'TVQ',
    'Total',
    'Devise',
    'Référence',
  ];

  static const String _bom = '﻿';
  static const String _crlf = '\r\n';

  /// Returns the CSV text. Every row, including the last, ends with CRLF.
  /// With [withBom] a UTF-8 byte order mark is prepended so spreadsheet apps
  /// detect the encoding. The category column holds "code - text" when a
  /// category code is set.
  String export(
    List<BookkeepingDraft> drafts, {
    BookkeepingCsvLocale locale = BookkeepingCsvLocale.en,
    bool withBom = false,
  }) {
    final StringBuffer out = StringBuffer();
    if (withBom) out.write(_bom);
    final List<String> headers =
        locale == BookkeepingCsvLocale.fr ? headersFr : headersEn;
    out.write(headers.map(_escape).join(',') + _crlf);
    for (final BookkeepingDraft d in drafts) {
      final String? code = d.categoryCode;
      final String category =
          (code == null || code.isEmpty) ? d.category : '$code - ${d.category}';
      final List<String> cells = <String>[
        formatDate(d.date),
        _neutralizeFormula(d.payee),
        _neutralizeFormula(category),
        formatCents(d.subtotalCents),
        formatCents(d.gstCents),
        formatCents(d.qstCents),
        formatCents(d.totalCents),
        _neutralizeFormula(d.currency),
        _neutralizeFormula(d.sourceReference),
      ];
      out.write(cells.map(_escape).join(',') + _crlf);
    }
    return out.toString();
  }

  /// `1234` -> `12.34`, `-5` -> `-0.05`. No thousands separator.
  static String formatCents(int cents) {
    final String sign = cents < 0 ? '-' : '';
    final int abs = cents.abs();
    final String frac = (abs % 100).toString().padLeft(2, '0');
    return '$sign${abs ~/ 100}.$frac';
  }

  /// ISO 8601 date, `YYYY-MM-DD`.
  static String formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Prefixes a single quote to text cells a spreadsheet would read as a
  /// formula (leading = + - @, tab or carriage return). Numeric columns are
  /// generated from integers and are not passed through here.
  static String _neutralizeFormula(String v) {
    if (v.isEmpty) return v;
    switch (v[0]) {
      case '=':
      case '+':
      case '-':
      case '@':
      case '\t':
      case '\r':
        return "'$v";
    }
    return v;
  }

  static String _escape(String v) {
    if (v.contains(',') ||
        v.contains('"') ||
        v.contains('\n') ||
        v.contains('\r')) {
      return '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }
}
