# Witnessed runs

A human follows this document to verify the app still does what the
acceptance issues (#1332–#1337) say it does. Christopher tests at most
once a day, only when there is something new; this list is built so a
fresh run is 10–15 minutes per journey, no code reading required.

The acceptance bullets for each journey live in the tracking issue
listed in its section. The automatable half of every journey is pinned
by a headless `flutter test` (J2 / J4 / J5 have one today; J1, J3, J6
have CI gates). The witnessed half — a person looking at the screen —
is what this document covers.

## Reporting a failure

If a step does not match "good", post one comment with:

1. **Build** — the version number from the **About** screen, e.g. `10.1.187`.
2. **Journey + step** — `J3 / step 4` for example.
3. **What happened** — one or two sentences, what you saw vs. what you expected.
4. **Screenshot** — attached to the comment; the failing screen is enough, no log file required.

Open issues at <https://github.com/pistisAI/pistisai-app/issues>. Tag
the matching tracking issue (`#1332`–`#1337`) in the body so triage
groups it with the rest of the journey evidence.

## Four journeys if time is short

If you only have time for four, do these — they cover four different
surfaces (onboarding, mail, OCR + approval, durability) and the rest
of the list mostly re-runs what they exercise:

- **J1** — install to model ready (gates everything else; skip if already up).
- **J3** — IMAP mailbox, triage, drafts. The "drafts never send" check is the privacy claim in one click.
- **J5** — scanned invoice → draft → Confirm → CSV export.
- **J6** — backup, wipe, restore. Proves nothing is held hostage by local disk.

---

## J1 — install to model ready in 30 minutes  [#1332](https://github.com/pistisAI/pistisai-app/issues/1332)

**Open:** the freshly installed desktop app — no prior session, no Hermes
already running. On Linux, the binary is the AppImage you downloaded; on
macOS the `.dmg`; on Windows the `.exe` installer.

**Do:**

1. Launch the app. The setup wizard starts on the **Welcome** step.
2. Pick an access profile (Personal / Sealed / Public). Personal is the
   default and is what every journey below assumes.
3. **Hermes install** step: click *Install*. The app shells out to its
   bundled installer.
4. **Hermes location** step: confirm the path detected by the app. If
   the field is blank, the installer did not finish — go back to step 3.
5. **Connection method** step: pick *Same device* if Hermes is local,
   *Tailscale* otherwise.
6. **Connection test** step: click *Test*. Wait for the green tick.
7. **Hermes bot** step: confirm the bot model field is filled in. The
   first model is selected automatically.
8. **Completion** step: click *Finish*. The app lands on the chat hub.
9. Type `hello` in the chat box and press Enter. A model reply should
   appear in the same window.

**Good:** A reply to `hello` arrives in the chat window within 30 minutes
of first launching the app, and the timer in the wizard's *Completion*
step reads under 30 min.

**Most likely failure:** the **Hermes install** step finishes but the
*Hermes location* field stays empty. Cause: the binary was placed
outside the directory the app scanned, or `tailscale` is not on `PATH`
when you chose the Tailscale connection method. Fix: re-run the
installer with the default target, or install Tailscale and restart the
wizard.

**Step 3 in both states — two minutes, two screenshots (#1414).**
The device-level goldens pin how step 3 *renders* for both pin
relations; only a built app can show that it *inspects* the host
correctly. Run the wizard to step 3 twice and attach one screenshot
each:

- **A newer Hermes on `PATH`** (any current build): step 3 says the
  installed version is fine, mentions that newer versions work too, and
  shows **no** *Install* button.
- **An older Hermes on `PATH`** (e.g. `0.19.0`): step 3 offers an
  **update** to the pinned version. It must never offer to install a
  version *older* than the one detected.

If a run shows a warning on a newer Hermes, or an *Install* button
labelled with a version below the detected one, that is #1414
reappearing — comment on it with the two screenshots.

---

## J2 — documents cited to file and page  [#1333](https://github.com/pistisAI/pistisai-app/issues/1333)

**Open:** the chat hub (after J1). Then **Settings → Knowledge**.

**Do:**

1. In **Knowledge**, click *Add folder* and pick a directory with at
   least one PDF that has a real text layer (a contract, a manual, a
   report). Plain `.txt` and `.md` files also work; their citations
   show a character range instead of a page number.
2. Click *Re-index*. The status row turns to `Indexed N documents in M
   folders` when it is done.
3. Go back to the chat hub and type a question whose answer is in those
   documents — for example, *"On which page is the cancellation
   clause?"* or *"What is the warranty term?"*
4. When the reply arrives, look under it. Each `[1]`, `[2]`, … entry
   should show a real file name, and PDFs should also show a page
   number (`page 3 of contract.pdf`).

**Good:** every `[n]` listed under the reply resolves to a file that
still exists on disk, and the page number (for PDFs) matches the page
the cited text is on. A citation with no file name, or a wrong page
number, fails this journey.

**Most likely failure:** citations show file names but no page. Cause:
the PDF was scanned and has no embedded text layer — only the image
layer — so the indexer indexed the page but could not read its text.
Fix: re-export the PDF with OCR enabled, or run it through a real OCR
pass before adding it to the folder.

---

## J3 — mailboxes, triage, drafts, never send  [#1334](https://github.com/pistisAI/pistisai-app/issues/1334)

**Open:** the chat hub (after J1). Then **Connectors → Mail** (the IMAP
connector tile in the catalog).

**Do:**

1. Click *Add mailbox*. Fill host / port / username / password for a
   real IMAP account you control — Gmail with an app password, Fastmail,
   or a local Dovecot are all fine.
2. Click *Test connection*. Wait for the green tick.
3. Click *Triage now*. The card fills with a list of recent messages:
   category labels (e.g. *Receipt*, *Action required*, *Newsletter*).
4. Click *Draft replies* on at least one labelled message. A draft
   preview appears in the card.
5. Open your IMAP mailbox in a normal mail client (web or phone).
   Confirm the draft is sitting in **Drafts** of that account, not in
   **Sent**.
6. Return to the app. Click *Send* on the same draft if the button is
   present. **Confirm it asks for an explicit second confirmation, or
   that the button is missing entirely.**

**Good:** every draft the app produced is in the IMAP Drafts folder,
none of them moved to Sent. Sending requires the same one-human-approval
click as J5 — there is no background sender.

**Most likely failure:** the connector catalog does not show the Mail
tile after a fresh install, or shows it greyed out. Cause: the catalog
was built before the connector feature flag was on. Fix: open
**Settings → General → Reset catalog**, restart the app, and re-open
Connectors.

---

## J4 — receipts to GST/QST CSV  [#1335](https://github.com/pistisAI/pistisai-app/issues/1335)

**Open:** the chat hub (after J1). Then **Settings → Bookkeeping**.

**Do:**

1. Click *Import receipts*. Select one or more receipt files — images
   (`.jpg`, `.png`) or PDFs. Five to ten is enough.
2. The drafts list fills: one row per receipt, with date / payee /
   category / subtotal / GST / QST / total. Inspect each row; the
   categories pull from the local chart of accounts.
3. Click *Export CSV*. Pick a destination. The file is named
   `bookkeeping-YYYY-MM-DD.csv` by default.
4. Open the CSV in a spreadsheet (LibreOffice Calc, Excel, Numbers).
   Confirm it opens without an import wizard — that means the file is
   RFC 4180.

**Good:** every row's `GST 5%` column shows a number rounded to the
cent, `QST 9.975%` shows a number rounded to the cent, and
`subtotal + GST + QST = total` holds for every row. Tax codes and
payees appear with quotes around any comma or quote they contain.

**Most likely failure:** QST looks wrong on a Quebec receipt — it was
computed on `subtotal + GST` instead of on `subtotal` only. Cause: a
test fixture or older draft row that pre-dates the current tax
calculator. Fix: re-import the receipt; if the row is still wrong,
copy the row to a bug report with the receipt image attached.

---

## J5 — scanned invoice → confirmed receipt → CSV export  [#1336](https://github.com/pistisAI/pistisai-app/issues/1336)

v1 scope (owner decision of 2026-12-20): scan, review, confirm in the app,
CSV export, with one human approval (the *Confirm* button). The real desktop
action (typing or clicking in another application) moves to a later minor and
is not part of this run. Behaviour, code references, test coverage and known
limits: [J5 journey page](journey-j5-scanned-invoice.md).

**Who runs it:** an agent or a person, on the **published** build (not a dev
build), on Linux, and on a Windows VM for Windows. Take one screenshot per
step and post them on #1336 with the build version, commit and result.

**Before you start:** the app reads receipt images with a `tesseract` binary on
the PATH of the machine (`linux/runner/platform_channels.cc`,
`windows/runner/platform_channels.cpp`). Run `tesseract --version` first and
put the output in the evidence. If it is missing, step 2 produces no draft; that
is a failure of this run, not a pass. You need one image of an invoice or
receipt with a legible date and total (a 300 DPI scan or photo; no
handwriting). Note its file name.

**Open:** the chat hub (after J1), then **Settings → Bookkeeping**
(page title *Bookkeeping drafts*; route `/settings/bookkeeping`).

**Do:**

1. Screenshot the page before importing. It shows *No drafts yet. Import
   receipt images or a bank CSV.* and the button *Export confirmed (0)* is
   disabled.
2. Click **Import receipts** and pick the image. Screenshot the result: a
   snackbar *1 drafts added* and one row with the vendor, date and total read
   from the image, the chip **Needs review**, and the buttons **Confirm**,
   **Edit** and **Delete**.
3. Check the row against the paper: vendor, date, total, GST (TPS), QST (TVQ).
   If a value is wrong, click **Edit**, correct it, **Save**, and screenshot
   the dialog and the row. An edit always returns the row to **Needs review**.
4. If the row has no category, **Edit** and choose one; **Confirm** refuses a
   draft with no category or a zero total and shows *Choose a category and
   enter a non-zero total before confirming.* Screenshot that message if you
   see it.
5. Click **Confirm** (this is the one human approval). Screenshot the row: the
   chip becomes **Confirmed** and the button becomes **Reopen**. The export
   button now reads *Export confirmed (1)*.
6. Click **Export confirmed (1)** and save the file (suggested name
   `bookkeeping-confirmed.csv`). Screenshot the snackbar *Exported 1 confirmed
   drafts as bookkeeping-confirmed.csv*.
7. Open the saved CSV and screenshot it. Check: one header row, one data row,
   with the date, the vendor, the category, the subtotal, GST, QST, total and
   the currency, matching the row on screen.
8. Back in the app, click **Reopen**. Screenshot: the chip returns to **Needs
   review** and the export button is disabled again (*Export confirmed (0)*).
   Nothing is exported unless the person confirms.

**Good:** no row is confirmed until you click **Confirm**; the CSV contains
exactly the confirmed row and nothing else; **Reopen** takes it out again.

**What this run does not cover:** a desktop action on another application
(later minor). **Confirm** does not write an audit-log row today, so there is
no audit entry to check for this journey (the audit log is under Admin Center
→ Audit Logs, not Settings → About).

**Most likely failure:** no draft is added and the snackbar says text
recognition is not available on this device, or that no text was found. Cause:
`tesseract` is not installed or not on the PATH, or the image is below about
150 DPI or handwritten. Fix: install Tesseract, re-scan at 300 DPI; if the
receipt is handwritten, enter the values with **Edit** (the parser cannot read
handwriting).

---

## J6 — backup, wipe, restore, export, delete  [#1337](https://github.com/pistisAI/pistisai-app/issues/1337)

**Open:** the chat hub (after J1). Then **Admin Center → Backups**
(admin access required; if the Admin Center is missing, your access
profile is not Personal-with-Admin).

**Do:**

1. Click *Create backup*. Pick a passphrase. The row appears in the
   backups list with its size and timestamp.
2. Open the chat hub. Send a few messages so there is something
   non-trivial in the local store.
3. Click *Wipe local data* in the same Backups tab. Confirm. The app
   restarts to a fresh state — no chat history, no settings, no
   sessions.
4. Walk through the setup wizard again (Personal profile, same Hermes
   connection, **Finish**).
5. Back to **Admin Center → Backups**, click *Restore* on the backup
   from step 1. Enter the passphrase. Wait for the restore to finish.
6. Open the chat hub. Your messages from step 2 are back.
7. Click *Export* on the backup row. The file is saved next to your
   Downloads folder as `pistisai-backup-<timestamp>.zip`.
8. Click *Delete* on the backup row. Confirm. The row disappears from
   the list.

**Good:** after step 6 the chat history is identical to what it was in
step 2; after step 8 the backup file is gone from the list and the
disk.

**Most likely failure:** the *Restore* button accepts the passphrase but
fails with "wrong key" or "checksum mismatch". Cause: the passphrase
typed on Restore did not match the one chosen on Create — capital
letters, trailing spaces, and a different keyboard layout are the usual
suspects. Fix: delete and re-create the backup; the passphrase is set
at create time and is not recoverable.
