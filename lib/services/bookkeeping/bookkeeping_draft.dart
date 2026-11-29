import 'quebec_tax.dart';

/// Lifecycle of a bookkeeping entry. Only [draft] exists: Pistisai never
/// posts to an accounting system.
enum BookkeepingStatus { draft }

/// A read-only, unposted bookkeeping entry. Amounts are integer cents.
class BookkeepingDraft {
  const BookkeepingDraft({
    required this.date,
    required this.payee,
    required this.category,
    required this.subtotalCents,
    required this.gstCents,
    required this.qstCents,
    required this.totalCents,
    this.categoryCode,
    this.currency = 'CAD',
    this.sourceReference = '',
  });

  /// Builds a draft with GST and QST computed from [subtotalCents].
  factory BookkeepingDraft.withComputedTaxes({
    required DateTime date,
    required String payee,
    required String category,
    required int subtotalCents,
    String? categoryCode,
    String currency = 'CAD',
    String sourceReference = '',
  }) {
    final int gst = computeGstCents(subtotalCents);
    final int qst = computeQstCents(subtotalCents);
    return BookkeepingDraft(
      date: date,
      payee: payee,
      category: category,
      categoryCode: categoryCode,
      subtotalCents: subtotalCents,
      gstCents: gst,
      qstCents: qst,
      totalCents: subtotalCents + gst + qst,
      currency: currency,
      sourceReference: sourceReference,
    );
  }

  final DateTime date;

  /// Payee or description.
  final String payee;

  /// Free-text category.
  final String category;

  /// Optional account or category code.
  final String? categoryCode;

  final int subtotalCents;
  final int gstCents;
  final int qstCents;
  final int totalCents;
  final String currency;

  /// Reference to the local source, for example a local document id.
  final String sourceReference;

  /// Always [BookkeepingStatus.draft].
  BookkeepingStatus get status => BookkeepingStatus.draft;
}

/// A draft whose amounts do not add up. The draft is never corrected.
class BookkeepingIssue {
  const BookkeepingIssue({
    required this.index,
    required this.draft,
    required this.expectedTotalCents,
  });

  /// Position of the draft in the validated list.
  final int index;
  final BookkeepingDraft draft;

  /// subtotal + GST + QST, which differs from `draft.totalCents`.
  final int expectedTotalCents;

  int get differenceCents => draft.totalCents - expectedTotalCents;
}

/// Flags drafts where subtotal + GST + QST != total. Does not modify drafts.
List<BookkeepingIssue> validateDrafts(List<BookkeepingDraft> drafts) {
  final List<BookkeepingIssue> issues = <BookkeepingIssue>[];
  for (int i = 0; i < drafts.length; i++) {
    final BookkeepingDraft d = drafts[i];
    final int expected = d.subtotalCents + d.gstCents + d.qstCents;
    if (expected != d.totalCents) {
      issues.add(
        BookkeepingIssue(index: i, draft: d, expectedTotalCents: expected),
      );
    }
  }
  return issues;
}
