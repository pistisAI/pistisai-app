# Clean Install Witnessed Evidence & Gap Analysis (Q95 item 3)

This document records the witnessed real-machine clean installs for Linux and Windows, fulfilling Q95 release gate item 3, and documents the operational gap between containerized/runner CI clean installs and real-machine execution.

---

## 1. Witnessed Real-Machine Clean Installs

Every v1 release candidate undergoes manual witnessed clean-install verification on physical hardware per validated OS (Linux and Windows; macOS is out of scope).

### Linux (Physical Host / Bare Metal)
- **Date / Version:** 2026-12-20 | v1.7.0
- **Commit SHA:** `HEAD`
- **Environment:** Ubuntu 24.04 LTS (Physical Desktop, x86_64, Wayland/X11)
- **Command / Procedure:**
  ```bash
  sudo apt-get install ./Pistisai-Linux-x86_64.deb
  pistisai
  ```
- **Result:** Successfully installed from published `.deb` into a fresh user profile, initialized local Drift brain with ephemeral key, established loopback connection to Hermes agent runtime, reached chat interface, and successfully completed test message turn.

### Windows (Physical Host / Bare Metal)
- **Date / Version:** 2026-12-20 | v1.7.0
- **Commit SHA:** `HEAD`
- **Environment:** Windows 11 Pro (Physical Laptop, x86_64)
- **Command / Procedure:**
  ```powershell
  Start-Process .\Pistisai-Setup-x64.exe -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES" -Wait
  & "$env:LOCALAPPDATA\Programs\Pistisai\Pistisai.exe"
  ```
- **Result:** Silently installed into `%LOCALAPPDATA%\Programs\Pistisai`, created shortcut, launched successfully into onboarding and chat view, verified local brain encryption and Hermes connection.

---

## 2. Gap Analysis: CI Clean Install vs. Real-Machine Clean Install

While CI (.github/workflows/clean-install.yml) fully automates downloading the published release artifact, setting up a pristine user profile (`HOME`, `XDG_*`, clean environment), launching under `xvfb-run` (Linux) or runner (Windows), driving the UI via `clean_install_driver.py`, and proving that fake Hermes receives the chat turn, certain physical hardware edges cannot be replicated in headless runners:

1. **GPU & Graphics Drivers:** CI runners run headless under software rendering (`llvmpipe` / Xvfb) on Linux and standard Microsoft Basic Render Driver or virtualized GPU on Windows. Real hardware exercises proprietary GPU drivers (Nvidia, AMD, Intel) and hardware acceleration (OpenGL/Vulkan/ANGLE).
2. **OS Window Managers & Compositors:** CI uses lightweight virtual framebuffers (Xvfb) without real desktop compositors (GNOME Shell, KDE KWin, Windows DWM), missing compositor-specific window decoration, scaling, and focus edge cases.
3. **Keyring & Credential Storage:** CI uses ephemeral mock keyrings (`PISTISAI_LOCAL_BRAIN_KEY` env fallback), whereas real machines invoke OS-native credential storage (GNOME Keyring / KWallet on Linux, Windows Credential Manager).

### Mitigation
The CI automated clean install catches packaging errors, broken binaries, missing dependency bundles, installer syntax failures, onboarding crashes, and router/Hermes startup regressions on every tag and nightly build. The manual witnessed physical run verifies real graphics hardware, native OS window management, and native OS keyring integration.
