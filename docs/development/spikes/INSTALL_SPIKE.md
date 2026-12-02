# Install spike: unattended runtime, OCR and model (issue #1350)

Status: spike finding, not product behaviour. Depends on #1324 (the pinned Hermes install script and manifest, `scripts/hermes/install-hermes.sh`).
Scripts: `scripts/spikes/install/linux-install-spike.sh`, `scripts/spikes/install/windows-install-spike.ps1`; Windows run: workflow `Install spike (Windows)` (manual).

## How it was measured

Linux numbers come from one run in a Linux container (x86-64, Python 3.13, traffic through an egress proxy that allows only some hosts), as an ordinary non-root user with an empty home directory. No `sudo`, no `apt install`. One run each; times vary with the network, so treat them as orders of magnitude.

## Measured on Linux (non-root)

| Step | Seconds | MiB on disk | Result |
|---|---|---|---|
| Hermes 0.19.0 install via `install-hermes.sh` (venv, pinned wheel with SHA-256 check, dependencies from PyPI) | 297.9 | 225.6 | ok |
| Hermes health check on loopback (`health-check-hermes.sh`) | 2.2 | - | ok, "Hermes 0.19.0 is healthy on loopback" |
| Tesseract 5.3.4 engine, `apt-get download` + `dpkg -x` into a private prefix | 7.1 | 21.0 | ok, no admin |
| Language data eng + fra (tessdata_fast 4.1.0) | 301.6 | 5.0 | ok, but see the rate limit below |
| OCR of one English and one French rendered line | 0.2 | - | exact text back: "The quick brown fox jumps", "Où êtes-vous allé après déjeuner" (accents correct) |
| llama.cpp b6000 prebuilt server (CPU) | 1.1 | 31.3 | ok |
| Model download, Llama 3.2 1B Q4_0 (GGUF from an OCI registry), SHA-256 verified | 33.8 | 735.2 | ok |
| Model load, server healthy on 127.0.0.1 | 2.0 | - | ok |
| One chat completion ("Say hello in French.") | 0.4 | - | "Bonjour ! Comment allez-vous aujourd'hui ?", 10 tokens |

Totals: about 645 s wall clock for the three parts, about 1.0 GiB on disk (225.6 + 26 + 766.5 MiB).

Network and admin ledger (Linux):

- Admin rights: none needed for any step above. Everything lives in a user directory; the server binds 127.0.0.1 only.
- Hosts contacted: PyPI and its file host (Hermes and dependencies), the distribution's apt mirror (Tesseract packages), `raw.githubusercontent.com` (language data), `github.com` release assets (llama.cpp), Docker Hub registry and token host (model). When a wizard ships these downloads, each host must be listed in `docs/governance/legal/PRIVACY.md` and `web/privacy.html` and be started by the user. This PR adds no product code, so it changes neither file.
- Rate limit: the language-data download got HTTP 429 from `raw.githubusercontent.com`, and `curl --retry` recovered after about 300 s. A product installer should not fetch from that host; ship the data in the installer or host it ourselves.
- Dependency install is the slow part of Hermes (about 5 minutes here).

## Blocked in the spike sandbox (not a product verdict)

- Hugging Face, the Ollama registry and the UB Mannheim Tesseract download host were unreachable through the sandbox proxy (connection failed), so those routes were not tried. The model came from a Docker Hub OCI artifact, the only reachable model host. A real machine may behave differently.
- Only the one small model was tried.

## Windows

Not yet measured. The workflow `Install spike (Windows)` (`workflow_dispatch`, `windows-latest`) runs `windows-install-spike.ps1`, which attempts the same steps (pinned Hermes in a venv, silent UB Mannheim Tesseract per-user install plus eng and fra data, llama.cpp CPU release plus the same GGUF, and a `uv.exe` run followed by a Defender detection query) and uploads `results.json` and logs as the artifact `install-spike-windows`. The results table below is to be filled from that artifact once the workflow has run. The PowerShell script itself has not been executed yet.

First run (issue #1350): the `tesseract-install` step failed on the GitHub Windows runner with "The SSL connection could not be established" while downloading the installer from the UB Mannheim host. The script now requests TLS 1.2 (and 1.3 where available), retries each download three times with a 5 s then 15 s pause, and, if the direct download still fails, installs Tesseract with `choco install tesseract` and then `winget install UB-Mannheim.TesseractOCR`. The source that worked (`ub-mannheim-direct`, `chocolatey` or `winget`) is recorded in the step note and as `context.tesseractSource` in `results.json`. These fallbacks have not been run yet and may fetch from the same UB Mannheim host; the workflow must be rerun after this change is merged. The sandbox proxy blocked the UB Mannheim host and `github.com` release listings for this repository's tooling, so no alternative download URL could be confirmed from here; the UB Mannheim `github.com` repository is not used as a source.

Limits of that job:

- The hosted runner is an administrator account, so it proves "silent and scriptable", not "works without admin".
- Its Defender configuration may differ from a consumer PC. `uv.exe` has been reported by users as an antivirus false positive; the job only records what Defender logs on that runner. A clean Windows 11 VM check is still open and needs the owner's VM.
- Whether the upstream Hermes installer (as opposed to our pinned pip install) runs per-user without admin is not tested.

| Windows step | Seconds | Result |
|---|---|---|
| (to be filled from the artifact) | | |

## Not yet measured

- Anything on Windows or macOS.
- Whether Hermes's own local-model system downloads and loads a model unattended, and which endpoints report it. A separate llama.cpp server was used; Hermes was not pointed at it.
- Whether Hermes accepts a 1B model (context-window minimum) as its model.
- `hermes gateway` as a background service on Windows.
- Download time on the reference connection; the sandbox link is not representative.
- Peak memory and CPU use of the model server; speed beyond a 10-token reply.
- Tesseract through the app's own OCR path (only the command line was exercised).

## Go / no-go per step (Linux only)

| Step | Verdict | Why |
|---|---|---|
| Hermes pinned install, no admin | go | Headless, hash-checked, health check passes. Budget about 5 minutes and 230 MiB. |
| Tesseract eng + fra, no admin | go with a change | Engine and OCR work without admin via private-prefix unpack, but a wizard should bundle or self-host language data (rate limit) and ship its own engine build per OS rather than rely on distribution packages. |
| Local model server and small model | go for the mechanism | A user-space server plus a verified GGUF downloaded and answered in under a minute here. Model choice, and whether Hermes accepts it, are open. |
| Windows, macOS | open | Needs the workflow artifact and an owner VM. Anything that cannot be automated goes to the owner before it becomes a manual user step. |

Reproduce on Linux: `bash scripts/spikes/install/linux-install-spike.sh --work "$HOME/spike"` as a non-root user (stages `hermes`, `tesseract`, `model`; `--stage` selects one). It needs `python3` with Pillow for the OCR test image and `apt-get download` access for the Tesseract packages.
