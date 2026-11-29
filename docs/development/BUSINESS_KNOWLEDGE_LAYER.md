# Business knowledge layer (v1, service only)

Tracking issue: #1178.

## What exists

`lib/services/knowledge/knowledge_base_service.dart` indexes documents from
folders the person explicitly permits. There is no Settings screen yet, so the
service is registered in the service locator but nothing calls it from the UI.

- **Permission.** A folder is stored by its resolved real path in the
  `knowledge_folders` table. Only permitted folders are read. Revoking a folder
  deletes its rows from `knowledge_folders`, `knowledge_chunks` and `file_index`.
- **What is indexed.** `.txt`, `.md` and `.markdown` files, up to 1 MiB each and
  2000 files per folder. PDF text is not indexed yet (no PDF text extraction
  package is a dependency; this is a follow-up). Images are not read (no OCR).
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
  keyword search; the response says so, and a UI must show that.
- **Embeddings (optional).** `OllamaEmbeddingClient` only accepts loopback hosts
  and calls `/api/embed` and `/api/tags` of a local Ollama. It is not set by
  default, so by default no request is made at all. No cloud embedding path exists.
- **Deletion and backup.** The tables are covered by "delete all local data" and
  are not in the agent backup (`AgentBackupService.agentTables`).

## Not yet

Settings UI (add/remove folders, honest keyword/semantic label, opt-in for local
embeddings), PDF text, injecting results into chat prompts, cloud connectors.
