# Bookkeeping CSV Export (drafts only)

Status: library only (issue #1125). Code in `lib/services/bookkeeping/`.
There is no UI, no data source and no connector yet; nothing calls this module
in the app today.

## Rule: drafts only, no posting

Bookkeeping in Pistisai v1 is read-only. Entries are `BookkeepingDraft`
objects whose status is always `draft`. The module makes no network calls,
talks to no accounting vendor and never posts, sends or syncs anything. The
CSV is the universal fallback: a person imports it into their accounting
software themselves.

## CSV format

RFC 4180: comma separator, CRLF line endings (also after the last row),
fields containing `,`, `"`, CR or LF are double-quoted with `"` doubled.
UTF-8; an optional byte order mark (`withBom`) helps spreadsheet apps detect
the encoding. Dates are ISO 8601 (`YYYY-MM-DD`). Amounts are formatted from
integer cents with `.` as decimal separator and no thousands separator
(`1234567.89`).

| # | English | French | Content |
|---|---------|--------|---------|
| 1 | Date | Date | Draft date |
| 2 | Payee | Fournisseur | Payee or description |
| 3 | Category | Catégorie | Free text, prefixed `code - ` when a category code is set |
| 4 | Subtotal | Sous-total | Before tax |
| 5 | GST | TPS | Federal tax |
| 6 | QST | TVQ | Quebec tax |
| 7 | Total | Total | As recorded on the draft |
| 8 | Currency | Devise | `CAD` by default |
| 9 | Reference | Référence | Local source reference, e.g. a local document id |

Text cells starting with `=`, `+`, `-`, `@`, tab or CR get a leading `'` so
spreadsheets do not evaluate them as formulas. Amount columns are generated
from integers and are not altered.

## Taxes

`quebec_tax.dart` computes GST (5%) and QST (9.975%) from a subtotal in cents,
rounding half up per line (half away from zero for negative amounts). QST is
computed on the subtotal, not on subtotal plus GST. The rates are constants
valid as of 2026-11-28 and must be reviewed before each release.

`validateDrafts` returns the drafts where subtotal + GST + QST differs from the
total. It reports only; it never changes a draft. Exporting does not hide
mismatches: callers should show them to the person before they save the file.

## Not covered

Vendor connectors (QuickBooks Online, Acomba, Sage 50, Xero, Zoho Books, Odoo),
the first-pilot decision record, and the desktop-control path for systems
without an API remain open in #1125.
