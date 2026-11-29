# Pistisai Setup Guide

Pistisai is a privacy-first companion shell for Hermes. The setup wizard connects to Hermes on this device or another device in your tailnet. OpenClaw is an optional harness (skill package), not a wizard choice. The `pistisai_hosted` value exists in the setup model, but no hosted runtime service is verified or offered by this repository.

Ollama, LM Studio, and similar local model servers are optional support model providers for app-owned memory and background features. They are not the main agent endpoint.

---

## Prerequisites

| Requirement | Minimum | Recommended |
| --- | --- | --- |
| OS | Windows 10+, Ubuntu 20.04+ | Windows 11, Ubuntu 22.04+ |
| App hardware | No minimum defined yet; an ordinary desktop or laptop is expected to work | Same |
| Memory for a local model (optional) | A local provider with a model already loaded, or an NVIDIA GPU with 8 GB+ of video memory available right now, or Apple Silicon with 8 GB+ of unified memory | Same (system RAM alone never counts; AMD GPUs are detected but their available video memory is not read yet, so they do not count) |
| Storage | 500 MB app space | 2 GB+ plus model/agent runtime storage |
| Agent runtime | Hermes | Hermes is the only runtime the wizard connects to |
| Support model provider | Optional | Ollama or LM Studio for memory/background features |
| Secure mesh | Optional | Tailscale for multi-device and remote agent runtime paths |

Hardware detection reports two separate results. "App runtime" is reported as supported unless detection fails, because no hardware minimum is defined for the app itself yet. "Local model" uses the memory row above (system RAM alone never qualifies a machine) and applies only to hosting a model on this computer, never to running the app. If this computer does not meet it, a local machine we provide can host the model. The setup wizard shows both results.

GPU memory is read as follows. NVIDIA: `nvidia-smi` (Linux, Windows). AMD on Linux: `rocm-smi --showmeminfo vram --json` when installed, otherwise the amdgpu `mem_info_vram_total` file under `/sys/class/drm`. AMD on Windows: the 64-bit video memory value the driver writes to the registry; if the driver does not publish it, the GPU is listed with unknown memory rather than a guessed number. Apple Silicon (macOS, arm64): the GPU is detected, but it uses unified memory, so it has no separate video memory figure and the local-model decision uses total memory only. Intel and other GPUs are not detected. A missing tool or a command that times out means "not detected", never an error.

Cloud features are optional. Local agent runtime use does not depend on the `pistisai_hosted` model value.

---

## Step 1: Choose An Agent Runtime

Choose where your agent runtime will run before or during the setup wizard.

### Hermes

Use Hermes first when validating the current Pistisai direction. Install and start Hermes according to the Hermes project instructions, then provide its endpoint in the setup wizard.

### OpenClaw (optional harness)

OpenClaw is not a setup-wizard choice. `BackendType` is Hermes only, and runtime discovery does not scan port `18789`. The optional skill package is `services/openclaw-skills/pistisai/`, installed with `scripts/install-openclaw-skill.sh` when you run OpenClaw yourself. The app has no OpenClaw gateway control screen.

### Custom agent gateway

The current setup wizard does not offer a custom gateway. It connects to Hermes. `ConnectionMethod.custom` exists in code and is not shown on the connection step.

Do not use raw Ollama or LM Studio endpoints here. They are support model providers unless wrapped by an agent runtime.

---

## Step 2: Optional Local Model Support

Configure a local model provider only if you want Pistisai app features to use it for memory or background intelligence.

### LM Studio

Typical local endpoint:

```bash
http://localhost:1234
```

Model check:

```bash
curl http://localhost:1234/v1/models
```

### Ollama

Typical local endpoint:

```bash
http://localhost:11434
```

Model check:

```bash
curl http://localhost:11434/api/tags
```

Allowed uses:

- memory embeddings
- conversation summaries
- semantic search
- local classification
- OCR cleanup
- speech helpers where supported

Not allowed:

- main agent channel target
- desktop-control authority
- substitute for Hermes setup

---

## Step 3: Install Pistisai

### Download

Get the latest release for your platform:

- [Pistisai releases](https://github.com/pistisAI/pistisai-app/releases)

### Windows

1. Download the Windows installer.
2. Run the installer.
3. Launch Pistisai from the Start Menu.

If you only need a temporary or portable setup, download the Windows ZIP bundle instead and run `Pistisai.exe` directly.

### Linux AppImage

```bash
chmod +x Pistisai-linux.AppImage
./Pistisai-linux.AppImage
```

### Linux Deb Package

```bash
sudo dpkg -i <downloaded-package>.deb
Pistisai
```

---

## Step 4: Complete The Setup Wizard

The setup wizard is the authority for the first working configuration.

### Agent Runtime Selection

Select the agent runtime this device should use:

- Hermes on this device or another device in your tailnet. This is the only choice the wizard offers.
- OpenClaw is an optional harness and is not listed.
- Pistisai-hosted agent runtime (model value only; no verified hosted service)

### Runtime Location

Choose where that runtime lives:

- This computer
- Another device in your Tailscale tailnet
- A private server or VPS in your tailnet
- Pistisai-hosted runtime (setup-model placeholder; not a verified deployment path)

### Connection Test

The wizard checks:

- Runtime health
- Agent session support
- Tool/capability support
- Streaming support
- Voice and vision capabilities when exposed
- Network reachability through localhost, LAN, Tailscale, or custom URL

### Optional Support Model Provider

Choose whether app-owned background features may use:

- None
- Ollama
- LM Studio
- Custom local model endpoint

### Desktop Permissions

Grant only the permissions this device should expose:

- Screen capture
- Region capture
- Clipboard
- Window management
- Keyboard and mouse actions
- Shell commands
- File access

These permissions are device-scoped. Syncing your account does not automatically enable desktop control on every device.

### Optional Device Sync

Enable account-backed sync if you want:

- Conversation state across installed devices
- Agent runtime presence and device availability
- Shared avatar preferences
- Web or mobile access through a connector

---

## Step 5: Configure Tailscale For Remote Devices

Tailscale is the preferred secure transport for remote agent runtime and multi-device usage.

1. Install Tailscale on each device that should participate.
2. Sign in to the same tailnet.
3. Confirm devices can reach each other:

```bash
tailscale status
tailscale ping <runtime-device-name>
```

4. In Pistisai, choose the agent runtime device or enter its tailnet endpoint.

### Cloud Connector

For web/mobile access or cloud coordination, Pistisai should add an isolated per-user connector container to the user's tailnet. That connector coordinates sync and reachability. It does not grant desktop permissions by itself.

### Hosted Agent Runtime (model placeholder)

`pistisai_hosted` is a setup-model value only. No Pistisai-hosted runtime infrastructure or per-user container service is verified or offered by this repository. For a remote runtime, place the runtime device in your Tailscale tailnet or use a manual URL.

---

## Step 6: Verify The Setup

1. Open Pistisai.
2. Confirm the main channel shows a connected agent runtime.
3. Send a short test message.
4. Open the avatar/voice companion sidecar.
5. If the runtime plugin offers GUI control, allow it in GUI Automation. The app records that choice and does not capture the screen itself.
6. If using Tailscale, test from a second device.
7. If using a local model provider, run a memory/support-model health check from settings.

---

## Troubleshooting

### Agent Runtime Not Found

- Confirm the agent runtime is running.
- Check the endpoint and port.
- Use the wizard connection test.
- For remote runtimes, confirm Tailscale connectivity.
- Confirm you did not enter an Ollama/LM Studio endpoint as the agent runtime.

### Hermes Path Not Working

- Verify the Hermes service is running.
- Confirm the endpoint configured in the wizard.
- Check whether Hermes exposes the capabilities required by the selected feature.

### Local Model Provider Not Working

- Confirm the local model server is running.
- Check the support model provider settings.
- Test the model endpoint directly.
- Confirm the feature you are using is allowed to use local model support.

### Remote Device Not Reachable

```bash
tailscale status
tailscale ping <device-name-or-ip>
```

Confirm both devices are in the same tailnet and that the agent runtime is listening on the expected interface.

### Desktop Control Not Working

- Grant permissions on the device being controlled.
- Check that the action type is enabled.
- Review pending approvals.
- Confirm platform support for the requested action.
