/// Heuristic parsing of receipt text (OCR output) and bank CSV rows into
/// candidate values. Pure Dart, no I/O. Results are guesses that a person
/// reviews and edits before anything is exported.
library;

/// Values read from a receipt. Any field may be null when not found.
class ParsedReceipt {
  const ParsedReceipt({
    this.vendor,
    this.date,
    this.totalCents,
    this.gstCents,
    this.qstCents,
  });

  final String? vendor;
  final DateTime? date;
  final int? totalCents;
  final int? gstCents;
  final int? qstCents;
}

final RegExp _amountPattern = RegExp(
  r'(?<![\d.,])-?\$?\s?(?:\d{1,3}(?:[  ,.]\d{3})+|\d+)[.,]\d{2}(?!\d)',
);

/// Parses "12.34", "12,34", "$1,234.56", "1 234,56" into cents. Returns null
/// when [input] has no amount with exactly two decimals.
int? parseAmountToCents(String input) {
  final Match? m = _amountPattern.firstMatch(input.trim());
  if (m == null) return null;
  return _centsFromToken(m.group(0)!);
}

int? _centsFromToken(String raw) {
  String s = raw.replaceAll(r'$', '').replaceAll(RegExp(r'[\s ]'), '');
  final bool negative = s.startsWith('-');
  if (negative) s = s.substring(1);
  final Match? tail = RegExp(r'[.,](\d{2})$').firstMatch(s);
  if (tail == null) return null;
  final String whole =
      s.substring(0, tail.start).replaceAll(RegExp(r'[.,]'), '');
  final int? w = int.tryParse(whole.isEmpty ? '0' : whole);
  final int? f = int.tryParse(tail.group(1)!);
  if (w == null || f == null) return null;
  final int cents = w * 100 + f;
  return negative ? -cents : cents;
}

const Map<String, int> _months = <String, int>{
  'jan': 1,
  'janv': 1,
  'feb': 2,
  'fev': 2,
  'févr': 2,
  'fév': 2,
  'mar': 3,
  'mars': 3,
  'apr': 4,
  'avr': 4,
  'may': 5,
  'mai': 5,
  'jun': 6,
  'juin': 6,
  'jul': 7,
  'juil': 7,
  'aug': 8,
  'aou': 8,
  'août': 8,
  'sep': 9,
  'sept': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
  'déc': 12,
};

DateTime? _validDate(int y, int m, int d) {
  if (y < 1990 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) return null;
  final DateTime dt = DateTime(y, m, d);
  return (dt.month == m && dt.day == d) ? dt : null;
}

/// Finds the first plausible date in [text]. Understands `2026-11-28`,
/// `28/11/2026`, `11/28/2026`, `Nov 28, 2026` and `28 nov 2026`. For a numeric
/// `a/b/yyyy` the day comes first unless that is impossible.
DateTime? parseDate(String text) {
  final Match? iso = RegExp(r'(?<!\d)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)')
      .firstMatch(text);
  if (iso != null) {
    final DateTime? d = _validDate(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
    if (d != null) return d;
  }
  for (final Match m
      in RegExp(r'(?<!\d)(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})(?!\d)')
          .allMatches(text)) {
    final int a = int.parse(m.group(1)!);
    final int b = int.parse(m.group(2)!);
    final int y = int.parse(m.group(3)!);
    final DateTime? d = _validDate(y, b, a) ?? _validDate(y, a, b);
    if (d != null) return d;
  }
  final RegExp monthName = RegExp(
    r'(?:(\d{1,2})\s+([A-Za-zéûÉ]{3,5})\.?,?\s+(\d{4}))|(?:([A-Za-zéûÉ]{3,5})\.?\s+(\d{1,2}),?\s+(\d{4}))',
  );
  for (final Match m in monthName.allMatches(text)) {
    final bool dayFirst = m.group(1) != null;
    final String mon = (dayFirst ? m.group(2)! : m.group(4)!).toLowerCase();
    final int? month = _months[mon];
    if (month == null) continue;
    final int day = int.parse(dayFirst ? m.group(1)! : m.group(5)!);
    final int year = int.parse(dayFirst ? m.group(3)! : m.group(6)!);
    final DateTime? d = _validDate(year, month, day);
    if (d != null) return d;
  }
  return null;
}

List<int> _amountsIn(String line) => _amountPattern
    .allMatches(line)
    .map((Match m) => _centsFromToken(m.group(0)!))
    .whereType<int>()
    .toList();

/// Reads vendor, date, total and GST/QST (TPS/TVQ) out of receipt [text].
ParsedReceipt parseReceiptText(String text) {
  final List<String> lines = text
      .split(RegExp(r'\r?\n'))
      .map((String l) => l.trim())
      .where((String l) => l.isNotEmpty)
      .toList();

  String? vendor;
  for (final String l in lines.take(8)) {
    if (RegExp(r'[A-Za-zÀ-ÿ]{3,}').hasMatch(l) &&
        parseDate(l) == null &&
        _amountsIn(l).isEmpty &&
        !RegExp(r'^(receipt|reçu|facture|invoice|tel|tél)',
                caseSensitive: false)
            .hasMatch(l)) {
      vendor = l;
      break;
    }
  }

  DateTime? date;
  for (final String l in lines) {
    date = parseDate(l);
    if (date != null) break;
  }

  int? total;
  int? gst;
  int? qst;
  final List<int> allAmounts = <int>[];
  for (final String l in lines) {
    final String low = l.toLowerCase();
    final List<int> amounts = _amountsIn(l);
    if (amounts.isEmpty) continue;
    allAmounts.addAll(amounts);
    final bool isSub = low.contains('sub') || low.contains('sous');
    if (RegExp(r'\b(gst|tps|hst)\b').hasMatch(low)) {
      gst = amounts.last;
    } else if (RegExp(r'\b(qst|tvq|pst)\b').hasMatch(low)) {
      qst = amounts.last;
    } else if (!isSub &&
        RegExp(r'(total|montant|amount due|balance due|à payer)')
            .hasMatch(low)) {
      total = amounts.last;
    }
  }
  if (total == null && allAmounts.isNotEmpty) {
    total = allAmounts.reduce((int a, int b) => a > b ? a : b);
  }

  return ParsedReceipt(
    vendor: vendor,
    date: date,
    totalCents: total,
    gstCents: gst,
    qstCents: qst,
  );
}

/// One expense row read from a bank statement CSV.
class ParsedBankRow {
  const ParsedBankRow({
    required this.date,
    required this.description,
    required this.amountCents,
  });
  final DateTime date;
  final String description;

  /// Positive amount of money that left the account.
  final int amountCents;
}

/// Result of reading a bank CSV: expenses, plus how many rows were skipped.
class BankCsvResult {
  const BankCsvResult({
    required this.expenses,
    required this.skippedCredits,
    required this.skippedUnreadable,
  });
  final List<ParsedBankRow> expenses;

  /// Rows that were money in (deposits, refunds); they are not expenses.
  final int skippedCredits;

  /// Rows without a readable date or amount.
  final int skippedUnreadable;
}

/// Splits CSV [text] into records, honouring double quotes. [delimiter] is
/// `,` or `;`. Blank records are dropped.
List<List<String>> parseCsvRecords(String text, String delimiter) {
  final List<List<String>> rows = <List<String>>[];
  List<String> row = <String>[];
  final StringBuffer cell = StringBuffer();
  bool quoted = false;
  final String s = text.startsWith('\u{feff}') ? text.substring(1) : text;
  for (int i = 0; i < s.length; i++) {
    final String c = s[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == delimiter) {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      if (row.any((String v) => v.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cell.write(c);
    }
  }
  row.add(cell.toString());
  if (row.any((String v) => v.trim().isNotEmpty)) rows.add(row);
  return rows;
}

int _findColumn(List<String> header, List<String> names) {
  for (int i = 0; i < header.length; i++) {
    final String h = header[i].trim().toLowerCase();
    if (names.any(h.contains)) return i;
  }
  return -1;
}

/// Reads a bank statement CSV. Needs a header row naming a date column, a
/// description column and either one amount column (negative = money out) or
/// debit and credit columns. Returns null when the header is not recognised.
BankCsvResult? parseBankCsv(String text) {
  final String firstLine = text.split(RegExp(r'\r?\n')).firstWhere(
        (String l) => l.trim().isNotEmpty,
        orElse: () => '',
      );
  final String delimiter =
      ';'.allMatches(firstLine).length > ','.allMatches(firstLine).length
          ? ';'
          : ',';
  final List<List<String>> rows = parseCsvRecords(text, delimiter);
  if (rows.isEmpty) return null;
  final List<String> header = rows.first;
  final int dateCol = _findColumn(header, <String>['date']);
  final int descCol = _findColumn(header, <String>[
    'description',
    'libell',
    'memo',
    'payee',
    'name',
    'details',
    'nom',
  ]);
  final int debitCol =
      _findColumn(header, <String>['debit', 'débit', 'withdraw']);
  final int creditCol =
      _findColumn(header, <String>['credit', 'crédit', 'deposit']);
  final int amountCol = _findColumn(header, <String>['amount', 'montant']);
  if (dateCol < 0 || descCol < 0) return null;
  if (amountCol < 0 && debitCol < 0) return null;

  final List<ParsedBankRow> expenses = <ParsedBankRow>[];
  int credits = 0;
  int unreadable = 0;
  String cellAt(List<String> r, int i) => i >= 0 && i < r.length ? r[i] : '';
  for (final List<String> r in rows.skip(1)) {
    final DateTime? date = parseDate(cellAt(r, dateCol));
    int? out; // positive = money out
    if (amountCol >= 0) {
      final int? v = _centsFromAny(cellAt(r, amountCol));
      if (v != null) out = -v;
    } else {
      final int? d = _centsFromAny(cellAt(r, debitCol));
      final int? c = _centsFromAny(cellAt(r, creditCol));
      if (d != null && d != 0) {
        out = d.abs();
      } else if (c != null && c != 0) {
        out = -c.abs();
      }
    }
    if (date == null || out == null) {
      unreadable++;
      continue;
    }
    if (out <= 0) {
      credits++;
      continue;
    }
    expenses.add(ParsedBankRow(
      date: date,
      description: cellAt(r, descCol).trim(),
      amountCents: out,
    ));
  }
  return BankCsvResult(
    expenses: expenses,
    skippedCredits: credits,
    skippedUnreadable: unreadable,
  );
}

/// Like [parseAmountToCents] but also accepts whole numbers ("45").
int? _centsFromAny(String raw) {
  final String s = raw.trim();
  if (s.isEmpty) return null;
  final int? c = parseAmountToCents(s);
  if (c != null) return c;
  final int? whole = int.tryParse(s.replaceAll(RegExp(r'[\s$]'), ''));
  return whole == null ? null : whole * 100;
}
