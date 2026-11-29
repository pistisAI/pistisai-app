/// Quebec sales-tax helpers for bookkeeping drafts. Pure Dart, no I/O.
///
/// All amounts are integer cents.
library;

/// Federal GST rate: 5% expressed as 5000 / [taxRateScale].
///
/// These are the Quebec rates as of 2026-11-28. They are not fetched from any
/// source and MUST be reviewed against the current official rates before each
/// release and whenever a rate change is announced.
const int gstRateMicros = 5000;

/// Quebec QST rate: 9.975% expressed as 9975 / [taxRateScale].
///
/// Same review requirement as [gstRateMicros].
const int qstRateMicros = 9975;

/// Denominator for [gstRateMicros] and [qstRateMicros].
const int taxRateScale = 100000;

/// Computes `amountCents * rateMicros / taxRateScale`, rounded half up
/// (half away from zero for negative amounts such as refunds).
int _roundedTax(int amountCents, int rateMicros) {
  final int magnitude = amountCents.abs();
  final int tax = (magnitude * rateMicros + taxRateScale ~/ 2) ~/ taxRateScale;
  return amountCents < 0 ? -tax : tax;
}

/// GST on [subtotalCents], rounded half up to the cent (one rounding per line).
int computeGstCents(int subtotalCents) =>
    _roundedTax(subtotalCents, gstRateMicros);

/// QST on [subtotalCents], rounded half up to the cent (one rounding per line).
/// QST is computed on the subtotal, not on subtotal plus GST.
int computeQstCents(int subtotalCents) =>
    _roundedTax(subtotalCents, qstRateMicros);
