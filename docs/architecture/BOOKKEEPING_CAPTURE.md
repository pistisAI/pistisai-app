# Bookkeeping capture (receipts and bank CSV)

Part of #1190. Screen: Settings, "Bookkeeping" (`/settings/bookkeeping`).
Feeds the CSV exporter described in `BOOKKEEPING_CSV_EXPORT.md`.

## Flow

1. Import receipt images, or a bank statement CSV, with the system file picker.
2. Each file becomes one or more drafts (`BookkeepingEntry`): vendor, date,
   total, GST, QST, category. Nothing is exported yet.
3. A person reviews each draft, edits any field, and presses Confirm. Editing a
   confirmed draft un-confirms it. Confirm needs a category and a non-zero total.
4. Export writes a CSV of the confirmed drafts only, through
   `BookkeepingCsvExporter`. The person picks where the file is saved.

## What runs where

- Everything runs on the device. The code makes no network call (a test checks
  that no HTTP client is created during import, review and export).
- Drafts and the chart of accounts are stored in the app's local preferences.
  They are not encrypted by this feature.
- Receipt text comes from `OcrEngineService` (local Tesseract). It reads
  images only. Where the engine is not available (web, and desktop builds
  without the native engine) the screen says so and imports nothing.
- PDFs cannot be read yet: they are listed as not imported.
- Parsing is heuristic (`receipt_parser.dart`) and can be wrong. Missing
  values stay empty or zero for the person to fill in. GST and QST are only set
  when the receipt shows them; bank rows have no tax split and start at 0.
- Category suggestions are keyword rules over the chart of accounts, labelled
  "Suggested" until confirmed. No model is used.
- Only money-out rows of a bank CSV are imported; deposits are counted and
  skipped.

## Chart of accounts

A generic list of expense categories (code, name, keywords) seeded on first
use in the app language and editable on the screen. The code of an existing
account is fixed so drafts keep their link; removing an account makes its drafts
uncategorised and unconfirmed.

## Not done yet

- PDF text extraction; French OCR language data; better OCR quality.
- Category suggestions from a local model.
- Tax-split inference for bank rows; duplicate detection between receipts and
  bank rows.
