# Deployment Profiles

Issue #1128 (generic part). A deployment profile is a Settings choice,
General settings, "Deployment profile". It has two values and defaults to
**Personal**.

## Personal (default)

Today's behaviour, unchanged. Optional cloud model providers (Zhipu, Gemini,
Moonshot) are registered only when the build supplies their key and both
**Cloud services** and the cloud model switch are on
(`CloudOutboundPolicy.selectCloudProviders`, `lib/di/locator.dart`).

## Sealed

A sealed setup keeps the model local and limits larger cloud inference to
providers flagged `dpaBacked`, meaning enterprise providers covered by a Data
Processing Agreement.

- The provider set is filtered to `CloudOutboundPolicy.dpaBackedProviders`
  when the router's providers are registered at startup, and the router
  refuses a cloud LLM request to any provider outside that set on every
  request (`sealed_profile_provider_not_allowed`).
- The existing Cloud services consent switches are still required. There is
  no separate per-provider consent flow.
- **No provider is marked `dpaBacked` yet.** The set is empty on purpose: the
  code does not assert that any provider has an agreement. The project owner
  adds a provider id to `dpaBackedProviders` once its agreement is in place.
  Until then a sealed setup is offered no cloud provider.
- Choosing Sealed asks for confirmation. A change is read live by the router;
  the registered provider set is rebuilt at the next app start, so the change
  applies fully after a restart.
- The filter covers cloud LLM providers only. Other optional cloud features
  (Microsoft speech, Cloud services sync, crash reports) keep their own
  switches and are not changed by the profile.

## Local model readiness

The profile section shows whether this computer can load a local model. It is
derived from the existing local-inference check (`lib/services/hardware/`,
`LocalModelThresholds`), with no new thresholds:

| Local-inference result | Shown as |
| --- | --- |
| sufficient | ready |
| insufficient | not ready; a local machine we provide can host the model |
| unknown (no probe or no result) | unknown, said as such |

The mapping is `sealedLocalModelReadiness` in
`lib/services/deployment_profile.dart`.

## First-run access profiles

The setup wizard has an access step just before the last page. It is the
front door: four plain-language presets, each listing what it sets, with every
setting changeable before the user applies it. Deeper settings stay behind
Settings.

| Profile | Deployment | Cloud use | Screen control | Self-improvement |
| --- | --- | --- | --- | --- |
| Personal | personal | as set in Cloud services | off | off |
| Business | sealed | as set in Cloud services | off | off |
| Regulated | sealed | switches turned off | off | off |
| Operator | personal | as set in Cloud services | requested | requested |

"Requested" means the preset asks for it. It turns on only after the user reads
a plain-language risk summary and ticks a confirmation box for that setting.
Choosing the sealed deployment needs the same confirmation. Without it the
setting is left as it was. When this computer has no local Hermes home, screen
control and self-improvement cannot be enforced, so they are shown as not
available on this setup and stay off.

What the app can really set today: the deployment profile, the cloud switches
(off, or left as the user set them), screen control, and agent
self-improvement. Critical-action approval is always on and is listed as such.
These are listed as "not available yet" and are never applied or reported as
applied: local-model requirement (the sealed profile only shows readiness),
connector scopes, layout mode, backup and audit visibility, and cloud
attachment sharing.

Applying writes each setting through the service that owns it. Screen control
and self-improvement are written to the app-owned files the Hermes plugin
reads (`screen-consent.json`, `self-improvement-consent.json`): atomic write,
read-back, then an audit entry. A failure at any point leaves the setting off.
The result list shows, per setting, whether it was saved, already set, not
confirmed, failed or unavailable. The chosen profile id is stored under
`settings_access_profile_id`, with a flag when it was customized or not fully
applied; the settings themselves remain the source of truth.

After setup, self-improvement is switched in General settings; screen control
in its own settings page; the deployment profile and the cloud switches in
General settings.

A white-label brand can add profiles by configuration, without code:
`--dart-define=ACCESS_PROFILES_EXTRA='[{"id":"...","title":"...","summary":
"...","deployment":"sealed","cloud":"off","screen_control":false,
"self_improvement":false}]'`. An entry that cannot be read exactly is skipped,
missing values take the most restrictive choice, at most five profiles are
offered, and a configured profile cannot pre-grant a high-risk setting: the
wizard still asks for consent. Its text comes from the same configuration.

Code: `lib/services/access_profiles/`,
`lib/screens/onboarding/steps/access_profile_step.dart`,
`lib/widgets/settings/self_improvement_tile.dart`.

## Not in this change

- Re-opening the profile picker from Settings (the wizard can be re-run).
- Controls for connector scopes, layout mode, backup and audit visibility,
  and cloud attachment sharing.
- Blocking use when a sealed setup has no local model.

- Desktop control for sealed setups. The sealed machine hardware profile is in [Sealed Machine Hardware Profile](../deployment/SEALED_MACHINE_PROFILE.md).
- Vendor-specific configuration.
- Marking any provider as `dpaBacked`.
