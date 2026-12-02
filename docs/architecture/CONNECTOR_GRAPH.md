# Connector graph

How an account gets connected, what a connection is allowed to do, and where
the graph stops. The shape is deliberately small: a front door, an adapter
contract, and a runtime that refuses anything the account was not granted.

This document describes what is on `main` today. Hosted providers (Google
Workspace, Microsoft 365) are **not** implemented; the adapter contract is the
point where they attach.

## The front door

The person meets connectors in one place and never sees a provider's API.

```
Connector Center  (lib/screens/connectors/connector_catalog_screen.dart)
        |
        +-- catalog projection (lib/connectors/connector_catalog.dart)
        |      chips: all / connected / available
        |      search, category filter
        |
        +-- an account card  ->  connect  ->  authorization link
                                        \->  revoke
```

The catalog shows two things and nothing else: what is already connected, and
what is available to connect. `ConnectorCatalogView.query` is the only place
that decides which is which — the screen renders its result.

## The adapter contract

One provider, one adapter (`lib/connectors/connector_provider_adapter.dart`):

| Member | Meaning |
| --- | --- |
| `providerId`, `displayName` | identity in the catalog |
| `readOnly`, `canSend` | the outer bound: a provider that cannot send never offers a send scope |
| `offeredScopes` | every scope this provider may grant |
| `beginConnect(...)` | starts a connect operation, returns the authorization link |
| `revoke(...)` | tears the grant down |

Adapters declare; they do not act. The contract's own comment says it: *"Adapters
declare scopes and revocation. They do not open a network connection in this
version."* Network access belongs to the provider behind the adapter, not to the
adapter itself.

## What a scope is

`lib/connectors/connector_models.dart`:

- `ConnectorAccess { read, write, send }` — send is separate from write on
  purpose. A scope that writes a draft must never imply a scope that sends.
- `ConnectorTool` — the smallest thing a person can be granted.
- `ConnectorScope(id, toolId, label, access)` — a tool plus one access level.
- `ConnectorAccount` — status, `grantedTools`, `lastSuccessfulSync`,
  `pendingOperationId`, `pendingLinkExpiresAt`, `errorCode`.
- `ConnectOperation` — one attempt to connect, with its own id and expiry.

## The runtime refusals

`lib/connectors/connector_runtime.dart` is where the graph enforces itself. A
tool runs only when the account is active **and** the scope that grants it was
actually granted. `scopesAllowedFor` narrows what a connect may request to the
adapter's `offeredScopes`; a person may authorize a write scope without a send
scope and the runtime keeps that asymmetry. Revocation is two-sided: local state
is cleared, and `revokeRemote` reports whether the provider confirmed the grant
is gone.

## Storage

- Credentials: `lib/connectors/connector_secure_storage.dart`.
- Mailbox index: `lib/connectors/imap/imap_account_index.dart` — several IMAP
  mailboxes per person, each its own account id. A draft is written under the
  mailbox the message came from, and refused when that mailbox has been revoked.

## The email triage path

`lib/connectors/triage/email_triage_service.dart` reads messages through
`ConnectorService.read` and nothing else. Its header states the guarantee:

> Reads messages through `ConnectorService.read` only. This service never sends,
> never writes to the mailbox, and has no network client of its own.

It fails closed on revocation: account state is checked before every message and
again after classification, and a revoked or read-scope-less account stops the
run immediately — no further reads, classifications, notifications or decisions
logged.

The runtime half of that path is exercised against a real IMAP server in CI by
`.github/workflows/triage-real-imap.yml` and
`test/connectors/triage/email_triage_real_imap_test.dart`.

## Where the graph ends

| Concern | Today | Where it attaches |
| --- | --- | --- |
| Hosted providers (Google, Microsoft 365) | Not implemented | a new `ConnectorProviderAdapter` |
| Sending mail | Refused by design | a `send` scope, which no adapter offers |
| Triage classification | Loopback only | `email_triage_classifier.dart` |
| Notifications | In-app only | `lib/connectors/triage/` holds four files — classifier, controller, models, service — none of which delivers anything off-device |

The rule behind all four rows: a provider is an adapter, never a bespoke client
inside core, and no path may widen what the person authorized.
