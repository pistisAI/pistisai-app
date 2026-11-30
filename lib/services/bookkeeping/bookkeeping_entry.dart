import 'bookkeeping_draft.dart';
import 'chart_of_accounts.dart';

/// Where a suggested category came from.
enum CategorySource {
  /// Keyword rules over the chart of accounts.
  rules,

  /// A model running on this computer (loopback only).
  localModel,
}

/// A stored bookkeeping draft with its review state. Amounts are integer
/// cents; the subtotal is the total minus GST and QST.
class BookkeepingEntry {
  const BookkeepingEntry({
    required this.id,
    required this.date,
    required this.payee,
    required this.totalCents,
    this.gstCents = 0,
    this.qstCents = 0,
    this.accountCode,
    this.categorySuggested = false,
    this.categorySource,
    this.confirmed = false,
    this.currency = 'CAD',
    this.sourceReference = '',
  });

  factory BookkeepingEntry.fromJson(Map<String, dynamic> json) =>
      BookkeepingEntry(
        id: json['id'] as String? ?? '',
        date: DateTime.tryParse(json['date'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        payee: json['payee'] as String? ?? '',
        totalCents: (json['totalCents'] as num?)?.toInt() ?? 0,
        gstCents: (json['gstCents'] as num?)?.toInt() ?? 0,
        qstCents: (json['qstCents'] as num?)?.toInt() ?? 0,
        accountCode: json['accountCode'] as String?,
        categorySuggested: json['categorySuggested'] as bool? ?? false,
        categorySource: CategorySource.values
            .where((c) => c.name == json['categorySource'])
            .firstOrNull,
        confirmed: json['confirmed'] as bool? ?? false,
        currency: json['currency'] as String? ?? 'CAD',
        sourceReference: json['sourceReference'] as String? ?? '',
      );

  final String id;
  final DateTime date;
  final String payee;
  final int totalCents;
  final int gstCents;
  final int qstCents;

  /// Code of the chart-of-accounts entry, or null when not categorised.
  final String? accountCode;

  /// True while [accountCode] is a rule-based suggestion nobody has accepted.
  final bool categorySuggested;

  /// Who suggested [accountCode]; null for drafts saved before this was
  /// recorded, or with no suggestion.
  final CategorySource? categorySource;

  /// True once a person has confirmed this entry. Only confirmed entries are
  /// exported.
  final bool confirmed;
  final String currency;

  /// Base name of the source file (never a full path).
  final String sourceReference;

  int get subtotalCents => totalCents - gstCents - qstCents;

  BookkeepingEntry copyWith({
    DateTime? date,
    String? payee,
    int? totalCents,
    int? gstCents,
    int? qstCents,
    String? accountCode,
    bool clearAccount = false,
    bool? categorySuggested,
    CategorySource? categorySource,
    bool? confirmed,
  }) =>
      BookkeepingEntry(
        id: id,
        date: date ?? this.date,
        payee: payee ?? this.payee,
        totalCents: totalCents ?? this.totalCents,
        gstCents: gstCents ?? this.gstCents,
        qstCents: qstCents ?? this.qstCents,
        accountCode: clearAccount ? null : (accountCode ?? this.accountCode),
        categorySuggested: categorySuggested ?? this.categorySuggested,
        categorySource: categorySource ?? this.categorySource,
        confirmed: confirmed ?? this.confirmed,
        currency: currency,
        sourceReference: sourceReference,
      );

  /// The export draft, with the category name looked up in [accounts].
  BookkeepingDraft toDraft(List<BookkeepingAccount> accounts) {
    String name = '';
    for (final BookkeepingAccount a in accounts) {
      if (a.code == accountCode) name = a.name;
    }
    return BookkeepingDraft(
      date: date,
      payee: payee,
      category: name,
      categoryCode: accountCode,
      subtotalCents: subtotalCents,
      gstCents: gstCents,
      qstCents: qstCents,
      totalCents: totalCents,
      currency: currency,
      sourceReference: sourceReference,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'date': date.toIso8601String(),
        'payee': payee,
        'totalCents': totalCents,
        'gstCents': gstCents,
        'qstCents': qstCents,
        'accountCode': accountCode,
        'categorySuggested': categorySuggested,
        'categorySource': categorySource?.name,
        'confirmed': confirmed,
        'currency': currency,
        'sourceReference': sourceReference,
      };
}
