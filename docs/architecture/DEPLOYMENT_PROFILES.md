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

## Not in this change

- Desktop control for sealed setups.
- Vendor-specific configuration.
- Marking any provider as `dpaBacked`.
