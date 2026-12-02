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

Measured on a GitHub `windows-latest` runner (Windows Server 2025, build 10.0.26100.0, PowerShell 7.6.10) by the manual workflow `Install spike (Windows)`. Run [46976316592](https://github.com/pistisAI/pistisai-app/actions/runs/46976316592) on `origin/main` commit `4b779ef0` succeeded: 8 of 8 steps passed, and the Tesseract engine came from Chocolatey. The numbers come from the job log, which prints the same `results.json` table the job uploads as the artifact `install-spike-windows`; the artifact file itself was not downloaded.

| Windows step | Seconds | MiB on disk | Result | Note |
|---|---|---|---|---|
| `hermes-install` | 32.3 | 166.6 | ok | hermes-agent 0.19.0, SHA-256 verified, Python 3.12.10 |
| `hermes-health` | 3.2 | not measured | ok | status=ok, version 0.19.0, healthy after about 2 s |
| `tesseract-install` | 87.1 | empty in this run (see below) | ok | source=chocolatey, tesseract v5.5.3.20260724; the direct download failed first with 404 |
| `tesseract-langdata` | 1.6 | 15.5 | ok | `eng fra osd` listed under `C:\Program Files\Tesseract-OCR\tessdata` |
| `llama-server-install` | 1.0 | 36.5 | ok | llama.cpp b6000 |
| `model-download` | 11.5 | 735.2 | ok | Llama 3.2 1B Q4_0, SHA-256 verified |
| `model-load-and-chat` | 2.0 | not measured | ok | healthy after about 2 s; reply "Bonjour ! Comment allez-vous aujourd'hui ?" |
| `uv-defender-check` | 7.9 | not measured | ok | uv 0.8.17 runs; Defender detections total 0, mentioning `uv.exe` 0 |

Sum of the step times: 146.6 s. Sizes recorded for four steps add up to 953.8 MiB, without the Tesseract engine. The language-data size is the tessdata folder only (it contains the files the Chocolatey package ships plus the downloaded `eng` and `fra`).

What the run shows and does not show:

- The earlier SSL failure (run 46910534849) did not recur. The pinned UB Mannheim direct installer URL (`tesseract-ocr-w64-setup-5.5.0.20241111.exe`) now answers 404 from the runner on all three attempts, so the cause of the first failure was not diagnosed and is not needed any more.
- Verified in this review: nothing about a replacement official URL. The sandbox proxy blocks the UB Mannheim host and the Chocolatey site, so no new direct URL could be checked from here and none is pinned. The direct attempt is removed from the script; Chocolatey (`choco install tesseract`) is the primary path and `winget install UB-Mannheim.TesseractOCR` the fallback. The winget fallback has not run yet.
- The Chocolatey install is machine-wide under `C:\Program Files\Tesseract-OCR`, not per-user, and it needs admin. The earlier per-user silent install is not shown to work.
- The `tesseract-install` MiB cell is empty because the script measured the folder it had planned (`$tessDir`) before the fallback moved the install directory. The script now measures after the step, from the final directory; a manual run of this branch ([46986816703](https://github.com/pistisAI/pistisai-app/actions/runs/46986816703), commit `801b1b26`) then recorded `tesseract-install` at 14.7 s and 111.0 MiB (source=chocolatey, no direct attempt, 8 of 8 ok). The shorter time is not comparable with 87.1 s, which included three failed direct downloads and their pauses.
- OCR check (commit `175f5309`, manual run [46987962107](https://github.com/pistisAI/pistisai-app/actions/runs/46987962107) of this branch): the new `tesseract-ocr` step reads the fixture `scripts/spikes/install/fixtures/ocr-sample.png` (lines "Invoice total 125" and "Facture réglée à Québec", DejaVu Sans 44 px) with `tesseract -l eng+fra` and requires both lines exactly. Result with `eng+fra`: FAIL in 0.3 s. Tesseract returned `Invoice total 125 Facture réglée a Québec`: the English line and the accents é and é were right, but "à" came back as "a". So OCR runs on Windows, English works, and the French accent check is not met with the `tessdata_fast` models on this one synthetic image. The step was not loosened to hide this. The workflow job itself still ended green, because the script records step failures in `results.json`. Comparison run [46988350328](https://github.com/pistisAI/pistisai-app/actions/runs/46988350328) (commit `842c4961`) added a second strict step, `tesseract-ocr-best`, using `tessdata_best` 4.1.0 `eng` and `fra` (same raw.githubusercontent.com host, separate folder) on the same fixture. Outcome: `tessdata_fast` FAIL (0.2 s), `tessdata_best` FAIL (1.2 s, 18.5 MiB for the folder as the script measured it); both returned the identical text `Invoice total 125 Facture réglée a Québec`. So the better models do not fix the "à" misread on this image, and the default stays on fast.

Cause found with a local matrix (Linux, Ubuntu package `tesseract-ocr` 5.3.4, the same `tessdata_fast` and `tessdata_best` 4.1.0 `eng` and `fra` files, DejaVu Sans fixture variants at 44, 64 and 80 px with 30 and 100 px white margins, `--psm` 3, 6 and 7 on a single-line crop): the only factor that mattered was the language order. `-l eng+fra` gave "réglée a Québec" in every one of the variants (fast and best); `-l fra+eng` and `-l fra` gave "réglée à Québec" in every one. Font size, margin, page-segmentation mode and fast versus best made no difference. The script now uses `-l fra+eng`, and the check stays strict. Windows run [46990582461](https://github.com/pistisAI/pistisai-app/actions/runs/46990582461) (commit `e8da01f0`): `tesseract-ocr` (fast) ok and `tesseract-ocr-best` ok (18.5 MiB folder), both returning `Invoice total 125 Facture réglée à Québec`. One synthetic image only; this is not an accuracy benchmark, and it shows `tessdata_fast` is enough for this line. The cause is not diagnosed; it may be the synthetic image (font, size, no margin) rather than the models. Not tried: a larger or scanned image, other fonts, a different page-segmentation mode.

Limits of that job:

- The hosted runner is an administrator account, so it cannot show "works without admin" (`runnerIsAdmin` is True).
- Its Defender configuration differs from a consumer PC: Defender was available and real-time protection was off. `uv.exe` has been reported by users as an antivirus false positive; the job only records what Defender logs on that runner.
- A clean Windows 11 VM and a non-admin account are still pending the owner (needs a Windows licence).
- Whether the upstream Hermes installer (as opposed to our pinned pip install) runs per-user without admin is not tested.

## Not yet measured

- Anything on macOS.
- On Windows: a clean Windows 11 machine and a non-admin account (the owner's VM), an OCR check on a real image (one synthetic image reads correctly with `fra+eng`), and the winget fallback.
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
| Windows | go on a hosted admin runner, open for consumer PCs | All 8 steps passed in run 46976316592 (OCR on a fixture passes in run 46990582461 with `fra+eng`); Tesseract came from Chocolatey (machine-wide, admin). Non-admin, clean-VM and OCR-on-image checks are pending the owner. |
| macOS | open | Not measured. Needs an owner machine. Anything that cannot be automated goes to the owner before it becomes a manual user step. |

Reproduce on Linux: `bash scripts/spikes/install/linux-install-spike.sh --work "$HOME/spike"` as a non-root user (stages `hermes`, `tesseract`, `model`; `--stage` selects one). It needs `python3` with Pillow for the OCR test image and `apt-get download` access for the Tesseract packages.
