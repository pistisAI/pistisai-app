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

Measured once on a GitHub `windows-latest` runner (Windows Server 2025, PowerShell 7.6.10) by the manual workflow `Install spike (Windows)`, run [46910534849](https://github.com/pistisAI/pistisai-app/actions/runs/46910534849) on commit `0011b626`, which is `origin/main` at the time of the run. The numbers come from the job log, where the workflow prints the same `results.json` table it uploads as the artifact `install-spike-windows`. The artifact file itself was not downloaded in this review, so its contents are not checked here.

Runner context: the runner account was an administrator, Defender was available, and the runner reported real-time protection as off. None of this describes a consumer PC.

The step names in the table match the script. Result: 6 of 8 steps passed. The Tesseract engine install failed, so the run does not show that all three parts install unattended on Windows. No OCR check ran on Windows.

| Windows step | Seconds | MiB on disk | Result | Note |
|---|---|---|---|---|
| Hermes 0.19.0 install (venv, pinned wheel) | 36.4 | 166.6 | ok | SHA-256 verified, Python 3.12.10 |
| Hermes health check | 3.3 | not measured | ok | status=ok, version 0.19.0, healthy after about 2 s |
| Tesseract engine install (silent, per-user) | 122.3 | not measured | FAIL | "The SSL connection could not be established". Cause not diagnosed. |
| Tesseract language data (eng, fra) | 0.3 | 5.0 | FAIL | Did not run: `tesseract.exe` was missing after the engine failure. The 5.0 MiB is the value the script recorded. |
| llama.cpp b6000 server (CPU) | 0.9 | 36.5 | ok | |
| Model download, Llama 3.2 1B Q4_0 | 24.2 | 735.2 | ok | SHA-256 verified |
| Model load and one chat | 2.5 | not measured | ok | healthy after about 2 s; reply "Bonjour ! Comment allez-vous aujourd'hui ?" |
| `uv.exe` run and Defender query | 8.3 | not measured | ok | uv 0.8.17 runs; Defender detections total 0, detections mentioning uv.exe 0 |

Totals: the script's step times add up to 198.2 s. The job's install step took about 204 s wall clock. The four steps that recorded a size add up to 943.3 MiB. The Tesseract engine size is not measured.

Admin and antivirus, as far as the run shows:

- Admin needed: not measured. The runner was an administrator, so the run cannot show whether any step needs admin. The failed Tesseract install also means the per-user install is not proven either way.
- Defender and `uv.exe`: no detection on the runner (0 total, 0 mentioning `uv.exe`). The check does not show what a consumer PC would do.

First run (issue #1350): the `tesseract-install` step failed on the GitHub Windows runner with "The SSL connection could not be established" while downloading the installer from the UB Mannheim host. The script now requests TLS 1.2 (and 1.3 where available), retries each download three times with a 5 s then 15 s pause, and, if the direct download still fails, installs Tesseract with `choco install tesseract` and then `winget install UB-Mannheim.TesseractOCR`. The source that worked (`ub-mannheim-direct`, `chocolatey` or `winget`) is recorded in the step note and as `context.tesseractSource` in `results.json`. These fallbacks have not been run yet and may fetch from the same UB Mannheim host; the workflow must be rerun after this change is merged. The sandbox proxy blocked the UB Mannheim host and `github.com` release listings for this repository's tooling, so no alternative download URL could be confirmed from here; the UB Mannheim `github.com` repository is not used as a source.

Limits of that job:

- The hosted runner is an administrator account, so it cannot show "works without admin".
- Its Defender configuration may differ from a consumer PC. `uv.exe` has been reported by users as an antivirus false positive; the job only records what Defender logs on that runner. A clean Windows 11 VM check is still open and needs the owner's VM.
- Whether the upstream Hermes installer (as opposed to our pinned pip install) runs per-user without admin is not tested.

## Not yet measured

- Anything on macOS.
- On Windows: a clean Windows 11 machine (the owner's VM), a Tesseract install that succeeds, and an OCR check.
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
| Windows | open | On the runner, Hermes, llama.cpp, the model and the `uv.exe` check passed. The Tesseract engine install failed with an SSL error, so OCR on Windows is not shown. A clean-VM check needs the owner. |
| macOS | open | Not measured. Needs an owner machine. Anything that cannot be automated goes to the owner before it becomes a manual user step. |

Reproduce on Linux: `bash scripts/spikes/install/linux-install-spike.sh --work "$HOME/spike"` as a non-root user (stages `hermes`, `tesseract`, `model`; `--stage` selects one). It needs `python3` with Pillow for the OCR test image and `apt-get download` access for the Tesseract packages.
