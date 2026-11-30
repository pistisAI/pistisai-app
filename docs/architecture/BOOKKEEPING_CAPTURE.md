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
- PDFs cannot be read yet: they are listed as not imported (tracked on #1190).
- Parsing is heuristic (`receipt_parser.dart`) and can be wrong. Missing
  values stay empty or zero for the person to fill in. GST and QST are only set
  when the receipt shows them; bank rows have no tax split and start at 0.
- Category suggestions come from a model on this computer when one is found,
  otherwise from keyword rules over the chart of accounts. See "Category
  suggestions" below. A suggestion is labelled "Suggested by the local model"
  or "Suggested by keyword rules" until a person confirms or changes it.
- Only money-out rows of a bank CSV are imported; deposits are counted and
  skipped.

## Category suggestions

1. Once per import, the app looks for a local model with the existing
   harness-first detection (`detectLocalModelHarness`): Ollama, LM Studio or
   llama.cpp on a loopback address. A Hermes agent runtime is not used for
   this. The Hermes lookup inside detection only probes loopback addresses.
2. If a model is found, each draft is sent to it one at a time (never in
   parallel), up to 50 drafts per import. The prompt holds the vendor, a short
   description (clipped to 300 characters), the total, GST and QST, and the
   list of chart-of-accounts codes and names. It asks for exactly one code.
   File paths, other drafts and the rest of the receipt are not sent.
3. The answer is accepted only when it is exactly an existing account code.
   Anything else uses the keyword rule instead.
4. Each request has a 12 second timeout. After a timeout or error the rest of
   that import uses the keyword rules only.
5. If no model is found, or the endpoint is not loopback (`127.0.0.1`,
   `localhost`, `::1`), no request is made and the keyword rules are used.
   The check runs before every request in `LoopbackCategoryModel`.

The model path never uses a cloud provider and does not read the Cloud
services setting: it has no access to provider keys, and it only talks to a
loopback address. The web build has no local model path and uses the rules.

A person still confirms every draft. Picking a different category or
confirming clears the suggestion label; editing a confirmed draft un-confirms
it.
The suggestion source is stored with the draft on this device.

Tests (`test/services/bookkeeping/local_category_model_test.dart`) use fake
models and a fake HTTP client; none talks to a real model.

## Chart of accounts

A generic list of expense categories (code, name, keywords) seeded on first
use in the app language and editable on the screen. The code of an existing
account is fixed so drafts keep their link; removing an account makes its drafts
uncategorised and unconfirmed.

## Not done yet

- PDF text extraction; French OCR language data; better OCR quality.
- Model suggestions through Hermes or a cloud-hosted model (not planned:
  drafts stay on this computer).
- Tax-split inference for bank rows; duplicate detection between receipts and
  bank rows.
