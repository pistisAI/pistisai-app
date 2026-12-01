# Sealed Machine Hardware Profile

Status: specification and research for issue #1128. This document describes what
the code does today and labels everything else as planned, owner-side or open.
It contains no credentials, customer data or prices.

Pistisai runs on the client's computer if it has enough hardware; otherwise on a
local machine we provide. This profile covers the second case and the checks
that decide between the two.

## 1. Purpose and scope

A sealed machine is a dedicated computer that runs the app and a local agent
runtime for a sealed deployment (for example, a white-label brand serving a
regulated business). It must:

- keep working with no internet connection;
- do inference locally; larger cloud inference is allowed only through the
  existing, consent-gated, agreement-backed path (section 3);
- fall back to desktop control of an accounting application when that
  application has no usable API (section 7).

Out of scope here:

- App-owned desktop control as a product feature. It is tracked separately
  (#1240, continued in #1288 and #1289) and is described in
  [Desktop Control](../architecture/DESKTOP_CONTROL.md) and
  [Desktop Control Design](../architecture/DESKTOP_CONTROL_DESIGN.md). This
  profile only states what a sealed machine depends on from it.
- Physical provisioning, vendor selection and pricing (section 11).
- The generic personal/sealed setting, already shipped; see
  [Deployment Profiles](../architecture/DEPLOYMENT_PROFILES.md).

## 2. Two different things called "sealed"

| Term | What it is | Where it lives |
| --- | --- | --- |
| Sealed deployment profile | A software setting, `DeploymentProfile.sealed`. Changes cloud-provider rules. | `lib/services/deployment_profile.dart:12-21` |
| Sealed machine | A hardware and operations profile (this document): which computer, what it must demonstrably run, how it is networked and backed up. | This document |

A sealed machine runs the app with the sealed deployment profile selected. A
client's own capable computer can run the sealed profile too; then no provided
machine is needed.

## 3. Sealed profile versus personal profile

Both profiles are the same build. The differences that exist in code today:

| Aspect | Personal (default) | Sealed | Code |
| --- | --- | --- | --- |
| Stored value | Anything missing or unknown reads as personal | `sealed` only when chosen | `lib/services/deployment_profile.dart:16-20`, `lib/services/settings_preference_service.dart:197-205` |
| Cloud model providers registered at startup | Any provider whose key is supplied, after the Cloud services and cloud model switches are on | Same switches still required, then filtered to `dpaBackedProviders` | `lib/services/cloud_outbound_policy.dart:37-56` (filter at `:52-54`) |
| Providers allowed | Any registered | None today: `dpaBackedProviders` is empty on purpose; the owner adds an id once an agreement is in place | `lib/services/cloud_outbound_policy.dart:26` |
| Router request check | Cloud LLM requests follow consent | A cloud LLM request to a provider outside the allowed set is refused with `sealed_profile_provider_not_allowed`, read live on every request | `lib/services/router_server.dart:659-672` |
| Wiring | n/a | Profile read at startup for registration and per request by the router | `lib/di/locator.dart:296-300`, `:346` |
| Local model readiness | Not shown | Shown (ready, not ready, unknown); display only | `lib/services/deployment_profile.dart:35-48`, `lib/widgets/settings/deployment_profile_tile.dart` |
| Blocking use when no local model | No | No: the "local model requirement" setting is not available yet | `lib/services/access_profiles/access_profile.dart:37-38` |
| First-run presets that select it | Personal, Operator | Business, Regulated (Regulated also turns the cloud switches off) | `lib/services/access_profiles/access_profile.dart:158-175` |

Not changed by the profile (they keep their own switches): Microsoft speech,
Cloud services sync, crash reports and every other optional cloud feature (see
[Deployment Profiles](../architecture/DEPLOYMENT_PROFILES.md)).

Separation rules for this profile:

- A sealed machine's provisioning data (accounts, device names, endpoints)
  never goes in this repository. A brand supplies configuration at build time
  (`ACCESS_PROFILES_EXTRA`, see Deployment Profiles); brand-specific material
  lives in the brand's own fork.
- No credentials or customer data belong in a profile, a preset or a doc.
  Secrets are supplied through environment variables or the app's secret
  storage, never committed.

## 4. App-runtime tier

Question answered: can the app itself run on this computer?

What the code does (`lib/services/hardware/local_model_capability.dart:17-52`):

- The result is `supported` when the platform probe returns an architecture or
  a total-memory figure; otherwise `unknown`.
- There is deliberately no `unsupported` value and no hardware minimum. The
  code comments call "an ordinary desktop or laptop" an assumption, not a
  measured threshold.
- It is computed separately from, and never feeds, the inference check
  (`lib/services/hardware/hardware_capability_service.dart`; the host probe is
  read after the harness check).

Profile statement: the app-runtime tier is "an ordinary desktop or laptop on
Linux or Windows". That is an assumption, not an enforced minimum. A numeric
minimum is an open question (section 12). Installation is covered by the
[Linux](installation/LINUX.md) and [Windows](installation/WINDOWS.md) guides.
Desktop control on the sealed machine additionally needs Linux or Windows
(section 7).

## 5. Inference tiers (defined by evidence the app checks)

The app uses no RAM or VRAM threshold. Owner decision Q35 (#1220): detect the
agent harness first, then use only that harness's own evidence; host RAM, an
invented free-VRAM gate or Apple unified memory alone never produce
"sufficient". The tiers below are therefore stated as what a machine must
demonstrably show, not as hardware numbers.

How the check works:

1. `detectLocalModelHarness` tries, in order, Hermes managed, Ollama,
   LM Studio, then a standalone llama.cpp server, on loopback only
   (`lib/services/hardware/local_model_harness.dart:35,39-70`; non-loopback
   hosts are never queried).
2. For Hermes managed it reads `GET /api/local-models/status` and
   `GET /api/local-models/catalog` on the Hermes dashboard
   (`local_model_harness.dart:126-150`). Status gives loaded models; the
   catalog gives per-build `fits` and `spilled` flags for this machine.
3. `evaluateLocalModelCapability` is a pure rule over that evidence
   (`local_model_capability.dart:266`, Hermes branch from `:324`).
4. A host hardware snapshot may be attached for display but does not decide the
   result.
5. The whole check times out after 15 seconds and then reports unknown
   (`hardware_capability_service.dart:36`).

The app reads only status and catalog. It does not call a Hermes hardware
endpoint, in keeping with the harness-first rule.

| Tier | Result | What the machine must have shown | Reason codes |
| --- | --- | --- | --- |
| Proven local | `sufficient`, shown as ready | The harness reports at least one loaded model, or (Hermes) a catalog build that fits fully on GPU without spilling | `hermesLoadedModel`, `hermesCatalogGpuFit`, `loadedModel` |
| Not proven | `insufficient`, shown as not ready (a provided local machine can host the model) | The harness is reachable but reports no loaded model, or only builds that spill to system RAM, or no fitting build | `providerWithoutLoadedModel`, `hermesCatalogSpillOnly`, `hermesCatalogNoFit` |
| Unknown | `unknown`, shown as unknown | No probe on this platform, no harness found, or the harness gave no usable evidence (for example its dashboard answered 401) | `unsupportedPlatform`, `noHarnessDetected`, `harnessEvidenceUnavailable` |

Notes:

- "Proven local" is a statement about evidence at check time, not a promise of
  speed. Per the owner decision, local-only mode may be slower on lower-tier
  devices; that is acceptable and not a blocker.
- The readiness mapping is `sealedLocalModelReadiness`
  (`lib/services/deployment_profile.dart:37-48`). It adds no thresholds.
- Illustrative only, not a requirement and not a tested configuration: a
  desktop with a discrete GPU, or a workstation-class machine, is the kind of
  hardware on which a harness may report a fitting build. Which machine to
  provide is decided from the harness's evidence on that machine, not from this
  paragraph.
- Whether a "Not proven" machine is acceptable for a sealed machine when the
  reason is spill-only (slower, but working) is an open question (section 12).

## 6. Offline requirements

The sealed machine must work with no internet. What the code supports today:

- Harness detection queries loopback only (`local_model_harness.dart:35`).
- Cloud services are off by default; loopback and private-network calls (local
  Hermes, Ollama, LM Studio, Tailscale) do not need that consent
  (`lib/services/cloud_egress.dart`).
- Under the sealed profile no cloud provider is registered while
  `dpaBackedProviders` is empty (section 3), so inference cannot leave the
  machine.
- The local brain and chat history are stored on the device
  ([Privacy Policy](../governance/legal/PRIVACY.md)).

What a sealed machine needs on disk, installed before it goes offline:

- the app build for the brand;
- a local agent runtime (Hermes is the primary tested path) and at least one
  local model already downloaded and loaded, since a model download needs a
  network;
- the accounting application and any license or activation it requires,
  provisioned owner-side;
- the planned desktop-control components (section 7), when they exist.

Not verified: that every start-up path (sign-in, session bootstrap, update
checks, plugin install) works with no network. No offline end-to-end test of a
sealed install exists in the repository. This is listed as owner-side
verification and as an open question; do not describe the machine as verified
offline until it has been tested.

## 7. Desktop-control dependency (accounting fallback)

Owner decision: when an accounting application's API is unavailable, desktop
control is the fallback, and it must work offline. It stays separate from the
generic app-owned desktop-control work (#1240, now #1288 and #1289).

Status today ([Desktop Control](../architecture/DESKTOP_CONTROL.md)):

- No desktop control works yet. `DesktopControlService` exists with consent,
  policy and audit, but its backend reports every capability unsupported and it
  refuses every act; nothing calls it.
- The only enforced GUI-control path is the Hermes plugin consent gate, for
  Hermes only. Once consent is on, the plugin's computer-use clicks and typing
  do not go through the per-action approval card (a documented gap).
- Native screen capture and input handlers exist in the Linux and Windows
  runners but are ungated and not called by the app.
- macOS has no native desktop-control channels, and per owner decision Q39
  macOS desktop control is not available. A sealed machine that needs the
  accounting fallback therefore runs Linux or Windows.

Planned slices a sealed machine depends on, in the design's order
([Desktop Control Design, section 6](../architecture/DESKTOP_CONTROL_DESIGN.md)):
hardening of the native surface, the core service with a fake backend, approval
wiring and accounting policy, the harness bridge, consent UI, read backends per
OS, act backends per OS.

Design defaults relevant to accounting software (planned, not shipped):

- Off by default; read-only after consent; accounting applications are
  read-only plus drafts.
- Commit actions (post, send, submit, pay, file, approve, delete) are
  hard-blocked in the v1 design, and every act needs a person's approval,
  consistent with the product rule that a person approves sends and critical
  actions.
- A harness is required to reason about the screen. On an offline sealed
  machine that harness must use the local model (section 5).

The acceptance item "desktop-control path verified against one accounting
application" is not done. It needs the slices above, real hardware and a
licensed accounting application (section 11).

## 8. Networking

- Default: no inbound access. The embedded router binds to loopback
  (`allowRemoteAccess` defaults to false, `lib/services/router_server.dart:102`).
  A sealed machine keeps it that way unless another device must reach it, and
  then an auth token is required (generated when remote access is on).
- Tailscale/VPN is an enterprise feature and stays one ([Launch](../LAUNCH.md):
  customer-owned VPN or Tailscale for Business and Enterprise). It is not needed
  for an offline machine and is off unless the customer sets it up. The app can
  discover a running Tailscale daemon
  (`lib/services/tailscale_integration_service.dart`); no code-level plan
  entitlement check was found there, so the enterprise limit is a plan
  statement today, not something that service enforces.
- Outbound: nothing leaves the device without consent
  (`lib/services/cloud_egress.dart`). Any new outbound host would need to be
  opt-in and listed in the privacy documents in the same change.

## 9. Backups

What exists: an encrypted agent-state backup (`AgentBackupService`,
`lib/services/agent_backup_service.dart`, `createSnapshot` at `:310`). It is
AES-256-GCM under an Argon2id-derived key from a user passphrase; a lost
passphrase makes the backup unrecoverable.

Included: conversations and timeline, memories, personality and identity rows,
a short list of agent preferences, and the agent action audit log. Never
included: secrets, account rows, business data and documents, clipboard and
desktop action history, logs and cloud-consent switches.

Expectations for a sealed machine:

- The backup covers the agent's state, not the accounting data. The accounting
  application's own data needs its own backup routine, set up owner-side.
- Backups go to local or removable storage the customer controls; the
  passphrase is held by the customer and never stored in the repository.
- No scheduled or off-device backup is documented as shipped; the access
  profile setting "backup and audit visibility" is not available yet
  (`lib/services/access_profiles/access_profile.dart:45`).
- Whole-machine recovery (operating system, runtime, models) is an operations
  procedure and is owner-side.

## 10. Data handling

- No customer data, credentials or provisioning details are stored in this
  repository, profiles or presets.
- Accounting data stays on the machine; captures for desktop control are
  designed to stay in memory and never reach a cloud model without the existing
  cloud consent (design section 5, planned).

## 11. Owner-side and not done

Not done in this change (documentation only):

- Verifying the desktop-control path against one accounting application. Needs
  real hardware, a licensed application and the planned slices.
- Verifying offline operation of a sealed install end to end.
- Choosing, sourcing, imaging and delivering the provided local machine.
- Deciding which accounting applications are on the first supported list
  (design open question 4).
- Marking any cloud provider as agreement-backed (`dpaBackedProviders`).
- The backup routine for the accounting data.
- Any pricing or plan terms.

## 12. Open questions

1. Is a numeric minimum for the app-runtime tier wanted, or does "ordinary
   desktop or laptop" stay the rule?
2. For a sealed machine, is a spill-only result (works, slower) acceptable, or
   must the machine reach the "proven local" tier? Today spill-only maps to
   not ready.
3. Should the sealed profile block or warn when the local-inference check is not
   "proven"? The setting is not available yet.
4. Offline start-up: which flows need a network today (sign-in, update checks,
   plugin install)? A test on a disconnected machine is needed.
5. The desktop-control design hard-blocks commit actions in accounting
   applications. How should the fallback complete a real task, for example a
   drafted entry that a person posts themselves?
6. Which accounting application is the first verification target, and on Linux
   or Windows?
7. Should the Tailscale enterprise limit be enforced in code, or stay a plan
   statement?
8. `DESKTOP_CONTROL_DESIGN.md` still plans macOS in its per-OS table. Should it
   be aligned with Q39?
