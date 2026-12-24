# J5 — scanned invoice to confirmed receipt and CSV export

Tracking issue: [#1336](https://github.com/pistisAI/pistisai-app/issues/1336).
Acceptance test: `test/acceptance/j5_scanned_invoice_approval_test.dart`,
reported by the CI check `Acceptance (J5 scanned invoice to receipt, one approval, Linux)`
(`.github/workflows/acceptance-j5-scanned-invoice-approval.yml`).

This page describes what the code does today. Where a part is not wired yet,
it says so. The step-by-step script an agent or person follows to witness the
journey on the published build is in
[Witnessed runs](witnessed-runs.md#j5--scanned-invoice--confirmed-receipt--csv-export--1336).

**v1 scope (owner decision of 2026-12-20):** scan → review → confirm in the
app → CSV export, with one human approval (the *Confirm* button). The real
desktop action (typing or clicking in another application) moves to a later
minor and is not part of the v1 acceptance test or the witnessed run.

## What the journey promises

A scanned invoice goes in, the app reads it on the device and turns it into a
draft receipt marked *Needs review*, a person confirms it, and only confirmed
receipts are written to the CSV export. Nothing is confirmed or exported
without the person pressing *Confirm*.

The one human approval in v1 is the *Confirm* button on a draft in **Settings →
Bookkeeping**: `BookkeepingService.confirm`
(`lib/services/bookkeeping/bookkeeping_service.dart:449`), called from
`lib/screens/settings/bookkeeping_screen.dart:224`. It sets a flag on the local
draft. It does not post, send or book anything anywhere, and it writes no
audit-log row today.

## What the user does, and what the app does

1. **Open Settings → Bookkeeping and choose *Import receipts*.** The picker
   accepts images (`png`, `jpg`, `jpeg`, `bmp`, `tif`, `tiff`, `webp`;
   `bookkeeping_service.dart:119`) and, outside the web build, PDFs (`bookkeeping_screen.dart:22-26`).
   The app reads each file through `BookkeepingService.importReceipts`
   (`bookkeeping_service.dart:316`).
2. **The app reads the image on the device.** `OcrEngineReceiptReader`
   (`bookkeeping_service.dart:56`) calls `OcrEngineService.extractText`
   (`lib/services/vision/ocr_engine_service.dart:100`). It asks the native
   Tesseract integration over the `pistisai/ocr_engine` platform channel
   first (the runner runs a `tesseract` binary found on the PATH:
   `linux/runner/platform_channels.cc`, `windows/runner/platform_channels.cpp`),
   and falls back to the `tesseract_ocr` plugin, which exists only on Android
   and iOS (`ocr_engine_service.dart:43-92`). If OCR is not available the file
   is skipped with a reason, not turned into an empty draft
   (`ImportSkipReason.ocrUnavailable`, `noText`). Scanned PDFs without a text
   layer are skipped too: OCR runs on images only (`bookkeeping_service.dart:70-74`).
3. **The text becomes a draft receipt.** `parseReceiptText`
   (`lib/services/bookkeeping/receipt_parser.dart:130`) extracts vendor, date,
   total, GST and QST. The draft gets a suggested account from a local model
   when one is found, otherwise from keyword rules. The draft is saved to
   device-local storage (`PreferencesBookkeepingStorage`,
   `bookkeeping_service.dart:21`) and shows the chip *Needs review*. Nothing is
   confirmed yet.
4. **The person reviews and confirms.** *Edit* opens a dialog; any edit
   un-confirms the entry, so the person always confirms the final values
   (`bookkeeping_service.dart:440`). *Confirm* refuses, and changes nothing,
   when the draft has no account or a zero total (`bookkeeping_service.dart:449-455`)
   and the screen says so. After *Confirm* the chip reads *Confirmed* and the
   button becomes *Reopen*, which returns the draft to *Needs review*.
   *Delete* removes the draft.
5. **The person exports.** *Export confirmed (N)* is disabled while N is 0. It
   writes only confirmed entries to a CSV file the person chooses, suggested
   name `bookkeeping-confirmed.csv` (`bookkeeping_screen.dart:186-218`,
   `BookkeepingService.exportConfirmedCsv`, `bookkeeping_service.dart:500`).
   The CSV has one header row and one row per confirmed receipt: date, vendor,
   account, subtotal, GST, QST, total, currency
   (`BookkeepingCsvExporter`, `bookkeeping_csv_exporter.dart`).
   J4 (#1335) uses the same exporter for its GST/QST CSV.

## Moved out of v1: the desktop action

The pipeline that lets an agent runtime type or click in another application
exists (`DesktopControlService.act`,
`lib/services/desktop_control/desktop_control_service.dart:417`, with
`ApprovalGateService`, one approval card per act, audit rows, and a denial that
sends no input). It is covered by its own tests and is not part of J5 v1.

It does not work in a shipped build today. The app registers
`UnsupportedDesktopBackend` (`lib/di/locator.dart:241`,
`lib/services/desktop_control/desktop_control_backend.dart:27`), which reports
every capability as `unsupported`, so a real act is refused before any approval
card appears. The per-OS backends, a consent and Stop UI, and a "send to
application" action on confirmed receipts are planned work for a later minor.
No bookkeeping code calls `DesktopControlService`. See also
[Desktop Control Architecture](../architecture/DESKTOP_CONTROL.md).

## What stays local

- OCR runs on the device (native Tesseract, or the Android and iOS plugin). No
  image or text is sent to a service.
- Receipt drafts are stored in the device's local preferences and the CSV is
  written where the person saves it (`bookkeeping_screen.dart:196-216`).
- Category suggestions come from a local model when one is found, otherwise
  from keyword rules; the screen states they are never sent to a cloud service
  (`bookkeepingOcrNote` in `lib/l10n/app_en.arb`).

## What the acceptance test covers

File: `test/acceptance/j5_scanned_invoice_approval_test.dart` (ten tests; the
file name is kept so the required check keeps its name).
CI: the check `Acceptance (J5 scanned invoice to receipt, one approval, Linux)`
runs it on its own (`.github/workflows/acceptance-j5-scanned-invoice-approval.yml`).
It also runs inside the required `🧪 Flutter — smoke` check, because it is
listed in `scripts/ci/flutter_security_basic_tests.sh:53`.

What the test exercises for real:

- a deterministic invoice PNG generated in the test, decoded back and checked
  for ink;
- the real `OcrEngineService.extractText` code path (file check, channel call, trim);
- the real `parseReceiptText` and `BookkeepingService` import, confirm, edit,
  reopen, delete and CSV export, with hard-coded expected cents (subtotal
  40.00, GST 2.00, QST 3.99, total 45.99);
- the order that matters: a draft is unconfirmed and absent from the CSV; after
  confirm it is the one data row; after reopen, edit or delete it is out again;
  a draft with a zero total cannot be confirmed.

What the test stubs, stated plainly:

- **Tesseract's pixel read is stubbed.** The `pistisai/ocr_engine`
  MethodChannel is mocked and returns the exact text that was rendered into
  the PNG, because a headless `flutter test` has no native Tesseract binary.
  The test therefore does not prove that Tesseract reads a real scan. That is
  what the witnessed run on the published build shows.

What the test does not do:

- It does not run the screen or press any button, and it does not write the
  file through the save dialog. It calls the service methods the buttons call.

J5 stays open until the witnessed run is recorded on #1336 (evidence type
`witnessed`).

## Known limits

- **OCR needs `tesseract` on the machine.** On desktop the runner calls a
  `tesseract` binary found on the PATH. Whether the installer provides one is
  not verified; the witnessed run records `tesseract --version`. Without it,
  imports are skipped with "text recognition is not available on this device".
- **Confirm writes no audit row and sends nothing.** It sets a local flag.
- **OCR quality depends on the scan.** Handwriting is not read. Receipt text
  goes through `extractText`, which uses the native engine's default language
  set or the plugin's English pack (`ocr_engine_service.dart:127`); the
  French-first default (`kDefaultOcrLanguages`, `:16`) applies to
  `extractTextMultilingual`, which the receipt reader does not call.
- **Images only.** PDFs are read through their text layer; scanned PDFs are
  skipped. OCR is not available on web (`ocr_engine_service.dart:52`).
- **Parsing is heuristic.** A missing date falls back to today, a missing total
  becomes 0 and cannot be confirmed (`bookkeeping_service.dart:399`,
  `confirm`, `:449-455`).
- **The desktop action is not in v1** (see above).
