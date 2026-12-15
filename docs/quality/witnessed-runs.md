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
- **J5** — scanned invoice → receipt, with one Approve and one Deny.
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

## J5 — scanned invoice → receipt, one approval  [#1336](https://github.com/pistisAI/pistisai-app/issues/1336)

Behaviour, code references, test coverage and known limits:
[J5 journey page](journey-j5-scanned-invoice.md).

**Open:** the chat hub (after J1). Then **Settings → Bookkeeping**.

**Do:**

1. Drop a real scanned invoice into the *Import receipts* picker — a
   photo of a paper invoice from your phone, or a flatbed scan. Low
   DPI is fine if the OCR can read the totals.
2. The receipt becomes a draft row with date / payee / total filled in
   from the OCR text. Review the row.
3. Click *Approve* on the draft. The row moves from *Drafts* to
   *Confirmed*.
4. Open a second invoice. This time click *Deny*. The row stays in
   *Drafts* (or is removed, depending on the version) — it does **not**
   become a confirmed entry.

**Good:** one Approve commits one row, one Deny commits zero rows, and
no invoice is auto-confirmed without the click. The audit log
(**Settings → About → Audit log**) shows one entry per approval with
the invoice's file name and timestamp.

**Most likely failure:** OCR returns gibberish on a low-DPI scan and no
draft is produced. Cause: the image was below ~150 DPI or the text was
handwritten. Fix: re-scan at 300 DPI; if the receipt is handwritten,
type the totals in by hand — the parser cannot read handwriting.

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
