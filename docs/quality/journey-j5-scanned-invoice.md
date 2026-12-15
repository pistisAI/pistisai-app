# J5 — scanned invoice to receipt, one approval

Tracking issue: [#1336](https://github.com/pistisAI/pistisai-app/issues/1336).
Acceptance test: `test/acceptance/j5_scanned_invoice_approval_test.dart`,
reported by the CI check `Acceptance (J5 scanned invoice to receipt, one approval, Linux)`
(`.github/workflows/acceptance-j5-scanned-invoice-approval.yml`).

This page describes what the code does today. Where a part is not wired yet,
it says so. The step-by-step script a person follows to witness the journey is
in [Witnessed runs](witnessed-runs.md#j5--scanned-invoice--receipt-one-approval--1336).

## What the journey promises

A scanned invoice goes in, the app reads it on the device and turns it into a
receipt, and any action that types or clicks on another application to commit
that receipt runs only after exactly one human approval. A denied or timed-out
approval sends no input.

Two separate human decisions exist in this journey, and they are enforced in
two different places. Keep them apart when reading the rest of the page:

| Decision | Where | Enforced by |
|---|---|---|
| Confirm a receipt draft into the books | **Settings → Bookkeeping**, the *Confirm* button on a draft | `BookkeepingService.confirm` (`lib/services/bookkeeping/bookkeeping_service.dart:449`), called from `lib/screens/settings/bookkeeping_screen.dart:224` |
| Approve one desktop act (a click, typed text or key chord on another app) | The in-app approval card | `DesktopControlService.act` (`lib/services/desktop_control/desktop_control_service.dart:417`) and `ApprovalGateService` (`lib/services/approval_gate_service.dart`) |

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
   first, and falls back to the `tesseract_ocr` plugin, which exists only on
   Android and iOS (`ocr_engine_service.dart:43-92`). If OCR is not available the
   file is skipped with a reason, not turned into an empty draft
   (`ImportSkipReason.ocrUnavailable`, `noText`). Scanned PDFs without a text
   layer are skipped too: OCR runs on images only (`bookkeeping_service.dart:70-74`).
3. **The text becomes a draft receipt.** `parseReceiptText`
   (`lib/services/bookkeeping/receipt_parser.dart:130`) extracts vendor, date,
   total, GST and QST. The draft gets a suggested account from a local model
   when one is found, otherwise from keyword rules. The draft is saved to
   device-local storage (`PreferencesBookkeepingStorage`,
   `bookkeeping_service.dart:21`) and shows *Needs review*. Nothing is
   confirmed yet.
4. **The person reviews and confirms.** *Edit* opens a dialog; any edit
   un-confirms the entry, so the person always confirms the final values
   (`bookkeeping_service.dart:440`). *Confirm* refuses, and changes nothing,
   when the draft has no account or a zero total (`bookkeeping_service.dart:449-455`).
   *Delete* removes the draft.
5. **The person exports.** *Export* writes only confirmed entries to a CSV file
   the person chooses (`bookkeeping_screen.dart:186`,
   `BookkeepingService.exportConfirmedCsv`, `bookkeeping_service.dart:500`).
6. **Committing in another application (computer use).** When an agent runtime
   asks to type or click in another app, the request goes through
   `DesktopControlService.act`, either from the app or through the loopback
   harness bridge (`lib/services/desktop_control/desktop_bridge.dart`, which
   needs its own token). The pipeline is, in order
   (`desktop_control_service.dart:417-612`):
   1. consent: refused with `read_only` unless the person turned on input control (`:460`);
   2. policy: invalid acts are refused (`invalid_act`), and an act whose target
      the card cannot describe is refused without asking (`target_not_described`, `:485`);
   3. the backend must report input control as available, else `unsupported` or
      `needs_os_permission` (`:463-475`);
   4. a `desktop.act.requested` audit row is written, then **one approval card**
      is raised through `ApprovalGateService` with category `desktopInput`,
      which always requires a person (`approval_gate_service.dart:133`);
   5. on approval, consent and the target are checked again just before
      dispatch; a changed target is refused (`target_changed`, `:582`);
   6. a `desktop.act.approved` audit row is written; if that row cannot be
      written the act does not run (`:598`);
   7. only then `_backend.act` is called (`:603`), and a final `desktop.act`
      row records the outcome.

## Where the one approval happens, and what is refused without it

The approval for a desktop act is the card raised in step 6.4. It covers exactly
one act: a second act raises a second card, and an approval is never reused
(`desktop_control_service.dart:488`, a fresh id per act).

Without that approval the act is refused and no input is sent:

- denied by the person: result `approval_denied`, audit row `desktop.act.denied`
  with `authorizedBy: user` (`:538-562`);
- no answer: the gate denies after its timeout (five minutes by default,
  `approval_gate_service.dart:128`), result `approval_timeout`;
- consent revoked or "Stop desktop control" while the card is open: the card is
  denied and the act is refused (`consent_revoked`, `stopped`; `:166-185`).

Separately, a receipt draft is never counted as booked until the person
presses *Confirm*, and export includes confirmed entries only.

## What stays local

- OCR runs on the device (native Tesseract, or the Android and iOS plugin). No
  image or text is sent to a service.
- Receipt drafts are stored in the device's local preferences and the CSV is
  written where the person saves it (`bookkeeping_screen.dart:196-216`).
- Category suggestions come from a local model when one is found, otherwise
  from keyword rules; the screen states they are never sent to a cloud service
  (`bookkeepingOcrNote` in `lib/l10n/app_en.arb`).
- The desktop bridge is loopback only and needs its own token
  (`desktop_bridge.dart:12-20`, `lib/di/locator.dart:451-459`).

## What the acceptance test covers

File: `test/acceptance/j5_scanned_invoice_approval_test.dart` (nine tests).
CI: the check `Acceptance (J5 scanned invoice to receipt, one approval, Linux)`
runs it on its own (`.github/workflows/acceptance-j5-scanned-invoice-approval.yml`).
It also runs inside the required `🧪 Flutter — smoke` check, because it is
listed in `scripts/ci/flutter_security_basic_tests.sh:53`.

What the test exercises for real:

- a deterministic invoice PNG generated in the test, decoded back and checked
  for ink;
- the real `OcrEngineService.extractText` code path (file check, channel call, trim);
- the real `parseReceiptText`, `BookkeepingService` import, confirm and CSV export,
  with hard-coded expected cents (subtotal 40.00, GST 2.00, QST 3.99, total 45.99);
- the real `DesktopControlService` and `ApprovalGateService` pipeline: one card
  per act, no input before the approval, approvals not reused, the audit rows
  requested → approved → act in order, and a denial that sends no input.

What the test stubs, stated plainly:

- **Tesseract's pixel read is stubbed.** The `pistisai/ocr_engine`
  MethodChannel is mocked and returns the exact text that was rendered into
  the PNG. The test therefore does not prove that Tesseract reads a real scan.
- **Desktop input is a recording backend.** `_RecordingBackend` counts and
  records acts instead of sending OS input. The production backend is not used.

What the test does not do:

- It does not link the two decisions. The receipt draft and the desktop act are
  driven separately in the test; the denial test checks that the draft stays
  unconfirmed and the backend saw no act, but no production code makes a
  receipt confirmation wait on a desktop approval.
- It does not run the screen or press any button.

The test file header says the real-OCR and real-desktop-input legs are the
witnessed run. That run is not recorded yet; J5 stays open until it is
(#1336, evidence type `witnessed`).

## Known limits

- **Desktop input does not work in a shipped build today.** The app registers
  `UnsupportedDesktopBackend` (`lib/di/locator.dart:241`,
  `lib/services/desktop_control/desktop_control_backend.dart:27`), which reports
  every capability as `unsupported`. A real act is refused before any approval
  card appears. The per-OS backends are planned work. See also
  [Desktop Control Architecture](../architecture/DESKTOP_CONTROL.md).
- **No production flow ties a receipt to a desktop commit.** Today the receipt
  is confirmed by the *Confirm* button in Settings → Bookkeeping, and desktop
  control is a separate pipeline an agent runtime can call. The journey title
  describes the guarantee of the second pipeline, which the test pins with a
  recording backend.
- **The Bookkeeping screen has *Confirm*, *Edit*, *Reopen* and *Delete*, and no
  *Deny* button** (`bookkeeping_screen.dart:340-362`). The witnessed-run script
  describes *Approve* and *Deny* on a draft; the *Deny* half is the approval
  card of the desktop pipeline, not a draft button.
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
