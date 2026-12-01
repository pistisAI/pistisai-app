# Business knowledge layer (v1)

Tracking issue: #1178.

## What exists

`lib/services/knowledge/knowledge_base_service.dart` indexes documents from
folders the person explicitly permits. Settings, "Business documents"
(`lib/screens/settings/knowledge_settings_screen.dart`, route
`/settings/knowledge`) lets the person add a folder with the system folder
picker, remove it (after a confirmation; its index rows are deleted, the files
are not touched), re-index one folder or all, and see per folder the number of
indexed files and passages and when a file was last indexed. It labels the
search mode (keywords only, or local embeddings with the server and model
named), the file types and limits, that PDFs
are indexed from their text layer (and which PDFs in a folder have none). It also
holds the "Use my documents in chat" switch (see "Cited chat answers"). On web
the page says the feature is not available.

- **Permission.** A folder is stored by its resolved real path in the
  `knowledge_folders` table. Only permitted folders are read. Revoking a folder
  deletes its rows from `knowledge_folders`, `knowledge_chunks` and `file_index`.
- **What is indexed.** `.txt`, `.md`, `.markdown` and `.pdf` files, up to 1 MiB
  each and 2000 files per folder. Images are not read (no OCR).
- **PDF text.** `lib/services/documents/pdf_text_extractor.dart` is a small
  reusable interface (`PdfTextExtractor`) that turns PDF bytes into text; the
  indexer reads the file bytes itself, only from permitted folders, and passes
  them in memory. The implementation uses PDFium through `pdfrx_engine`
  (pinned, MIT; PDFium is BSD-3/Apache-2.0). It opens documents from memory
  only, never from a URL, so it makes no network request. The PDFium library is
  fetched when the app is built, not when it runs. A PDF is read page by page
  and the text of all pages is chunked like any other file; chunk offsets are
  character offsets in that extracted text, pages separated by a blank line.
  A PDF of more than 200 pages is skipped (counted as too large). A PDF with no
  text layer (a scanned PDF) is not searchable: it is kept in `file_index` with
  no chunks so unchanged scans are not re-read, it is not counted as an indexed
  file, and the settings screen lists it as "no text layer (scanned)". A PDF
  that is password protected or damaged is skipped and counted in the run
  summary; nothing is stored for it. There is no OCR of scanned pages. On web
  there is no PDF extraction (the whole feature is unavailable there).
- **No escape.** Symbolic links are not followed while listing. Every file is
  resolved to its real path and must be under the permitted root, compared by
  path component, so a sibling folder with a similar name or a link to another
  folder is skipped.
- **Unchanged files.** Each file's SHA-256 is stored in `file_index`; a file with
  the same hash is skipped on the next run. Files that disappeared lose their rows.
- **Where it lives.** The local brain database on this device: `file_index`
  (path, hash, size), `knowledge_chunks` (chunk text, character offsets, optional
  embedding), `knowledge_folders`.
- **Search.** `search(query)` returns chunk text, real file path, chunk index and
  start/end character offsets, plus the mode used. Without embeddings it is
  keyword search; the response says so, and a UI must show that. Vector search
  is used only when every passage in the permitted folders has a vector from the
  model in use; otherwise the whole search is keyword search (a partly embedded
  index would silently leave passages out of the ranking).
- **Embeddings (local default).** See "Local embeddings default" below. In
  short: an embedding model on this computer is used when one is found, and
  search is keyword search otherwise. No cloud embedding path exists.
- **Deletion and backup.** The tables are covered by "delete all local data" and
  are not in the agent backup (`AgentBackupService.agentTables`).

## Local embeddings default

Decision for #1290 (the remainder of #1178). Before this change no embedding
client was ever set in the app (`lib/di/locator.dart` built
`KnowledgeBaseService` without one), so search was always keyword search.

**Default now.** `detectLoopbackEmbedding`
(`lib/services/knowledge/knowledge_embedding_detector.dart`) looks for an
embedding model on this computer and `KnowledgeBaseService
.refreshEmbeddingSource()` uses it:

- It asks only the default loopback addresses: Ollama `http://127.0.0.1:11434`
  (`/api/tags`, `/api/show`, `/api/embed`) and then LM Studio
  `http://127.0.0.1:1234` (`/v1/models`, `/v1/embeddings`). Every URL is checked
  with `isLoopbackUri` before a request (`sendLoopback` throws for any other
  host, and does not follow redirects). A non-loopback base is never contacted.
- A model counts as an embedding model when its name contains `embed`, or (Ollama)
  `/api/show` lists the `embedding` capability. It is chosen only after it
  returned a vector for a short probe text. Candidates are tried in name order,
  at most three, so the choice is stable. The app does not require a particular
  model name and does not download anything.
- The look-up runs in the background at start-up (core services; not on
  web, where the feature is unavailable), when Settings, "Business documents" opens, before each re-index, and
  when the person presses "Look for an embedding model again". It is
  sequential, each request is time-limited (3 s to list, 30 s to embed), and
  any failure means "none found".
- If nothing is found, search is keyword search with no error and no network
  call beyond the failed loopback look-up. There is no cloud embedding
  provider and no setting that points embeddings at a remote host.

**Why this default.** The app already promises that documents stay on the
device, and a loopback model server on the same computer keeps that promise
(the text of a passage goes to a process on this computer, not off it). Using a
model that is already running needs no download, no account and no new
dependency, and it improves search for people who have one while changing
nothing for people who do not. Keyword search remains the fallback because most
computers will not have an embedding model.

**Same model, always.** Each stored vector carries the model id
(`knowledge_chunks.embedding_model`). Search compares a query vector only with
vectors of the same model and only when all passages have one. When the model
in use changes, a file whose hash is unchanged but whose passages lack a vector
from the current model is re-read and re-embedded at the next re-index (it is
not counted as unchanged); until then search is keyword search and Settings
says how many passages are embedded. If the model stops answering, the rest of
that indexing run stores passages without vectors (one failure ends embedding
for the run, so a dead server costs one timeout, not one per passage) and the
next run tries again. If it stops answering at query time, that search falls
back to keywords.

**What Settings shows.** One line under the folders: "keywords only" when no
model is in use, "local embeddings, <server>, model <name>" when search is
using vectors, or that a model was found but only N of M passages are embedded
(re-index). A note says embeddings come only from a model server on this
computer and that nothing is sent to the cloud.

**Not covered.** There is no switch to turn the local default off (the only
data path is to a process on the same computer); the Hermes runtime's own
endpoint is not probed for embeddings; llama.cpp is not probed; only the
default ports are asked.

## Cited chat answers

`lib/services/knowledge/knowledge_chat_context.dart`, called from
`StreamingChatService.sendMessage`. The app does not run its own agent loop:
the agent runtime (Hermes) does the reasoning, and the app only supplies
context.

- **Off by default.** One global switch, "Use my documents in chat" in
  Settings, "Business documents" (`SettingsPreferenceService
  .isUseDocumentsInChatEnabled`, stored on this device). It is global rather
  than per conversation because a per-conversation flag would need a schema
  change and a control in the chat; the global switch is the smallest control
  that is honest. It is read at each message. With it off, no search runs and
  the message is sent unchanged.
- **What is sent.** With it on, each message is searched in the local index
  (the permitted folders only; the search reads the index, no file, and
  creates no HTTP client in keyword mode; with local embeddings on, the only
  request is the loopback call to the local embedding server). Up to 4 passages, each
  cut to 1000 characters and 3500 characters in total, are put in front of the
  message in a block tagged `[n] file name, characters a-b`, with an
  instruction to cite with `[n]`. The block carries the file name only, never
  the full path. If nothing matches, the message goes alone.
- **Consent.** The app cannot tell which model the agent runtime uses behind
  its address (a local Hermes can itself call a cloud model), so every route
  counts as cloud. Document text is therefore sent only while the existing
  Cloud services switch is on (`SettingsPreferenceService
  .isCloudServicesEnabled`, read through `CloudEgress.consentAllows`; an
  unreadable or missing switch counts as off). With it off, no search runs, no
  document text is sent, and the reply says so. A person who runs only a local
  model must still turn Cloud services on to use this; a way for the agent
  runtime to report that its model is local is a follow-up.
- **In the reply.** Under the assistant reply, the passages that were sent are
  listed as text (file name and character range; there is no safe helper to
  reveal a file), each marked "cited in the reply" or "sent, not cited" by
  looking for `[n]` in the reply. A `[n]` in the reply that was not sent is
  not shown as a source; a line says it was not among the passages sent. The
  list is recorded in the reply's metadata (`knowledge_sources`, file names and
  offsets only) and stored with the conversation like the reply itself.
- **PDF passages.** Passages from PDFs are cited like any other. The label
  `file name, characters a-b` counts characters of the text extracted from the
  PDF (pages joined by a blank line), not of the PDF file and not a page
  number, so for a PDF it names the file and a place in its extracted text but
  not the page. Page numbers are not stored yet. Scanned PDFs without a text
  layer have no passages and are never sent.
- **Where the text goes.** The passages travel in the user turn to the agent
  runtime, which keeps the turn in its own session like any other message. The
  app removes the block when it reads that transcript back, so the chat shows
  what the person typed.
- **Limits.** Only the Hermes turn path uses it; other send paths send the
  message alone and show no sources. Citations are the model's own markers: the
  app lists what it sent and which markers appear, it does not check that a
  claim is supported by the passage.

## Not yet

A switch to turn local embeddings off, probing other local servers or ports,
OCR of scanned PDFs, page numbers for PDF
citations, a signal from the agent runtime that its model is local, cloud
connectors.
