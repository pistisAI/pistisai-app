# Privacy Policy

_Last updated: 4 December 2026 · Effective: 4 December 2026_

> The public copy of this policy is at
> [https://example.com/privacy](https://example.com/privacy) (`web/privacy.html`).

Pistisai ("Pistisai," "we," "us," or "our") is the local-first hub delivered by
Pistisai for desktop and web. This Privacy Policy explains what information we
collect, how we use it, and the choices you have. Data stays on your own device
by default. Cloud features take effect when you sign in or turn them on.

**Local-first summary.** Your conversations, memory ("local brain"), and settings
are stored in a database on your own machine. We do not sell your data,
we do not use it for advertising, and we do not mine it to train models. When you
choose to sign in or turn on cloud services, a limited set of information is processed
as described below. Chat history is uploaded only when Cloud services is on,
including in the web app (section 2.2).

## 1. Who we are

Pistisai is software you run on your own devices, optionally connected to agent
runtimes and services that you choose. This policy covers the Pistisai desktop and
web applications and the first-party services that support sign-in and optional
cloud sync. If you connect Pistisai to third-party runtimes or model providers,
their handling of your data is governed by their own policies.

## 2. Information we collect

### 2.1 Account information (sign-in)

Sign-in is optional and is handled by Cloudflare Access (Cloudflare, Inc.). On
the sign-in page you prove your identity with a one-time code sent to your email
address, or with a Google or GitHub account where those options are offered.
Cloudflare then tells our service who signed in. We receive and store:

- your email address;
- an account identifier issued by Cloudflare Access;
- when Cloudflare Access provides them for your sign-in method: your name,
  nickname, profile picture link, language setting (locale) and whether your email
  address is verified.

Signing in also creates session, security and activity records on our server
(section 2.7).

When you are signed in and turn on cloud services, on the web app as well as on
desktop or mobile, we also store your conversations (section 2.2).

We do not receive your password, and we do not request access to your Gmail,
Google Drive, contacts, repositories, or other Google or GitHub services.

### 2.2 Content you create

Conversations, avatar memory, notes, and configuration you create in Pistisai are
stored locally on your device. On desktop and mobile:

- the local database (`local_brain.sqlite`) is encrypted at rest with
  SQLCipher-compatible AES-256; its key comes from your environment
  (`PISTISAI_LOCAL_BRAIN_KEY`) or the operating system keystore, not from the app
  config;
- chat history is kept in a separate file (`conversations.json.enc`) encrypted
  with AES-256 under its own key, stored in the operating system keystore.

The app never writes these keys to a plain file. If the keystore is unavailable,
chat history is not saved until it is available again. A history file the app can
no longer decrypt (for example after the keystore was reset) is kept aside under a
new name instead of being overwritten, and is removed when you delete your local
data. On web, settings are kept in the browser's origin-scoped storage. Chat
history is not written to browser storage. With Cloud services off, a web
session keeps the conversation in memory only and does not upload it. Turn on
your operating system's disk encryption (BitLocker, FileVault or LUKS) as well.
This content stays on your device unless you explicitly enable cloud services or
connect a remote runtime, in which case it is transmitted only to the destination
you have chosen. The avatar personality you set (agent name, tone settings and stage) is
sent to the agent runtime you connected, on your machine by default, which
includes it in the instructions for each reply; it therefore reaches the same
model provider your runtime uses for the conversation itself.

**Cloud services switch.** Device registration, brain sync and chat history
sync with our cloud service happen only after you turn on **Settings → General →
"Cloud services"** and confirm. The switch is off by default. While it is on, the
app sends:

- device registration and a heartbeat every 2 minutes: this device's ID, name,
  platform and app version, and, when Tailscale is running on this device, its
  Tailscale address;
- brain sync every 5 minutes: agent activity events and pending record changes
  stored on this device are uploaded, and recent events are downloaded;
- chat history, while you are signed in: your conversations and their messages
  are uploaded, and conversations saved on our server are downloaded.

Turning the switch off stops new uploads but does not delete data already on our
server.

**Host allowlist (partial).** Most of the app's own HTTP clients refuse any
request to a host that is not on this device or local network, not in our
published list of hosts, and not the address of an endpoint you configured (your
agent gateway or Hermes URL, or the base URL of a provider you added). This
covers the cloud model providers (GLM, Kimi, Gemini), the update check, the
calls to the Hermes runtime and local model servers, the account, admin,
conversation, backup, billing and log-upload calls to our server, the device
connector and the brain sync. It does not yet cover the mobile hub pairing probe,
the developer API tester in the debug screen, WebSocket and tunnel connections,
mailbox (IMAP/SMTP) connections and
third-party SDKs. The hosts of your configured endpoints are read from your
saved settings and kept in memory; only host names are kept.

**Request ledger (on this device, guarded clients only).** For each request made
through that client, allowed or refused, the app writes one row to the local
database on this device: the time, the host name, the reason code and whether
it was allowed. It does not store the path, query string, headers or body. The
newest 5,000 rows are kept and older rows are deleted. The ledger is not sent
to us. It covers only the guarded clients described above, not every request the app
makes. You can read it, newest first and filtered by allowed or blocked, in
Settings > General > Network activity log. The screen is read-only and the app
has no way to export it.

**Chat history on our server.** The app sends your conversations to our server
only when you are signed in **and** the Cloud services switch is on. That
includes the web app. The web app has no chat store in the browser: with the
switch off, the conversation exists only until you leave the page. With the
switch on, conversations, including the text of every message, are stored on
our server. Conversations stored on our server are kept until they are deleted.
The app does not yet offer a control to delete them; to have them removed,
contact us at the address in section 12.

On desktop, the avatar personality, avatar memory entries and a short context
summary are also written as plain, unencrypted Markdown files (`personality.md`,
`memory.md`, `context.md`) into the `pistisai` folder of your agent runtime's
skill directory (for example `~/.openclaw/skills/pistisai`), so the runtime can
read them. They are protected only by your operating system's file permissions
and disk encryption. Deleting your local data removes these three files; other
files in that folder are not touched.

### 2.3 Device and diagnostic information

To keep the app reliable we may process limited technical information such as
application version, operating system, and error/crash diagnostics. Crash reporting
is **off unless you turn it on** under Settings → General → "Send crash reports"
**and** Cloud services is also on. Either switch off means nothing is sent.
When both are on, crash reports (error message, stack trace, app version and operating
system) are sent to Sentry (Functional Software, Inc.), whose servers may be outside
your country. Reports are configured not to include your account details or a
history of your activity; an error message can still contain fragments of the data
being handled when the error happened. As with any internet connection, Sentry's
servers see the IP address the report comes from.

In the web app, while crash reporting and Cloud services are both on, the app's own diagnostic log lines are
also sent to our API server, each with its time, level, the page address without
its query string or fragment, and your browser's user agent. When crash reporting is
off, these lines stay in your browser and nothing is sent.

When you click **Check Now** in the update section of Settings, the app asks GitHub
(`api.github.com`) for the latest release, and downloading a release from the
download page opens a GitHub link; GitHub sees your IP address for those requests.
Images in release notes load only when you click them.

When you click **Install** for Hermes in the setup wizard, the app downloads the vendor's
installer (`install.sh`) from `https://raw.githubusercontent.com/NousResearch/hermes-agent/<tag>/scripts/install.sh`,
where `<tag>` is the release tag this build of the app was tested with
(`assets/pistisai/hermes/supported-hermes.json`, e.g. `v0.23.6`). The app pins the installer
to that tag so a new upstream release cannot silently change what gets installed. The
installer then runs on this computer; that host and any package registries the installer
contacts (for example `pypi.org` and `files.pythonhosted.org` to fetch the Python packages
the gateway needs) see your IP address and the files requested. Nothing is downloaded unless
you click Install, and the app sends nothing about you or your data in that request. A CI
operator can override the installer URL with the `HERMES_INSTALL_URL` environment variable,
which is the only situation in which `https://hermes-agent.nousresearch.com/install.sh` (the
vendor's moving "install the current stable" page) is contacted.

### 2.4 Spoken replies

Microsoft online speech (through the `edge-tts` tool) is **off by default**.
When you enable **Allow Microsoft online speech** and **Cloud services**, the text being
spoken for an online-voice reply is sent to Microsoft's speech service to
produce the audio. Local TTS remains available without this setting. See
`docs/governance/legal/CLOUD_PROVIDER_DATA_FLOW.md`.

### 2.5 Optional cloud model providers

By default Pistisai does not call third-party cloud LLMs. Optional cloud model
adapters (Zhipu/GLM, Moonshot/Kimi, and Google Gemini) require the **Cloud
services** switch, an explicit Settings opt-in (**Allow cloud LLM providers**),
and a build that supplies the matching API key (`GLM_API_KEY`, `KIMI_API_KEY`,
or `GEMINI_API_KEY`). Without that consent the adapters are not registered;
without a key they cannot call the provider. The router does not substitute a
cloud model when Cloud services is off. When all of those are present and you
select that
provider, the prompt and conversation content you send are transmitted to that
provider under their own terms. Local agent runtimes (for example Hermes) and
local support model providers (Ollama, LM Studio) stay on your machine unless
you point them elsewhere. The Hermes runtime may also contact `https://openrouter.ai` at startup to look up model metadata; Pistisai does not yet block this. Client-facing data flow:
`docs/governance/legal/CLOUD_PROVIDER_DATA_FLOW.md`.

### 2.6 Camera, microphone, screen, and desktop control

Optional vision (camera/OCR), voice, and desktop-control features operate under
your explicit, device-scoped permission. Media and screen data captured by these
features are processed locally or by the runtime you select; Pistisai does not
collect or retain this content on our servers. Screenshots, camera frames and
spoken-reply audio are written as plain temporary files into an app-owned folder
inside your operating system's temp directory; on macOS and Linux that folder is
readable only by your user account (mode 0700), and the app falls back to its own
support folder if the temp one cannot be used safely. Some are deleted right after use
(for example presence checks and screenshot analysis); the rest stay until the
operating system clears its temp directory or you delete your local data, which
removes the whole folder.

### 2.7 Records our server keeps when you sign in

This section applies only to the optional sign-in and cloud service. Nothing here
is collected while you use the app without signing in.

- **Sessions.** Each signed-in session is recorded in our database with a random
  session identifier, a hash of your sign-in token, its expiry time, the time of
  your last activity, your IP address and the user agent of your browser or app.
  The app can also copy its sign-in tokens (access, ID and refresh token) into
  that session record so that it can read them back from the server. These tokens
  are encrypted by our server (AES-256-GCM, bound to your account) before they
  are written to the database; the key is held in the server's configuration,
  not in the database. They are used only to restore your signed-in session. The server
  deletes sessions after they expire (it checks every 15 minutes) and keeps a
  limited number of active sessions per account; a session you sign out of is
  marked inactive and deleted when it expires.
- **Security and activity records.** The sign-in audit log, security events (for
  example a refused sign-in), account activity records and access to shared
  tunnels record your IP address and user agent with each event. Security event
  details store email addresses masked and without tokens.
- **Server logs.** The server's request log records the address of each request
  (with session tokens and credential-like query values removed), your account
  identifier, your IP address and your user agent. Log lines about sign-in,
  administration and email sending mask email addresses. In production these log
  files are rotated by size (at most five files of 10 MB each). Web-app log lines
  (section 2.3) go to a separate file capped at 10 MB, with one older file kept.
- **Retention of audit and security records.** The server deletes general
  audit log, sign-in audit log, security event and administrator audit log
  records older than 90 days (the operator can change this period; 90 days is
  the default). The purge runs automatically every 15 minutes, together with the
  session cleanup. Other server records, such as conversations and usage
  records, have no automatic deletion period; they are kept until they are
  deleted on request or when your account is deleted (section 7).
- **Server error reporting.** Separately from the app's "Send crash reports"
  switch, our servers send their own error reports to Sentry when the operator
  of the server configures a Sentry key (`SENTRY_DSN`). Your crash-report switch
  does not turn this off. These reports contain server errors, some server log
  messages and performance traces for a sample of requests, and can include your
  account identifier and the address of the request. They are configured not to
  attach user details, cookies, request or response bodies, database query data,
  or forwarding and client-IP headers. Before a report is sent, the
  `Authorization`, `Cookie`, `Set-Cookie`, Cloudflare Access assertion and
  `X-Api-Key` headers, cookies, and token-like parameters in the request address
  (such as `token`, `access_token` or `api_key`) are removed from it; other
  request headers can be included. An
  email address placed in a report's user data is removed, and authorization
  errors and 401, 403 and 404 responses are not reported.

### 2.8 Hosted website analytics

The hosted website allows a script from `https://static.cloudflareinsights.com`
(Cloudflare Web Analytics on Cloudflare's free plan). When that product is
enabled for the zone, Cloudflare adds the script to pages and the browser loads
it. The script is not part of the desktop or mobile apps. The request the script
makes goes to Cloudflare, so Cloudflare sees the page address and the browser's
IP address, as it does for any script loaded from that host. We keep this host
because the free plan does not let us remove or rebrand the beacon; that needs
a paid Cloudflare plan. It is separate from sign-in (section 2.1).

### 2.9 Your own mailbox (IMAP)

Off until you connect a mailbox yourself (Connectors, then **IMAP mailbox**).
Desktop app only; the web build does not offer it. You type the address of your
own mail server, the port, your username and your password or app password.
Pistisai has no default mail server and contacts none until you press
**Test connection** or **Connect**.

After you connect, the app contacts that server, and only that server, directly
from your device whenever an agent you allowed lists or reads your inbox. No
Pistisai server sees the connection, your password or your mail. The connection
must use TLS (TLS from the first byte, or STARTTLS before the login is sent);
an unencrypted connection is accepted only for a server on the same device
(loopback). The operating system checks the server certificate, and a
certificate that fails the check is not accepted. The mail server receives your
IP address, username and password, and handles them under its own terms.

Access is read-only by default. The app opens the inbox read-only, lists
recent messages and reads one at a time (sender, subject and text); it does not
mark messages as read or change the mailbox. An optional switch, off by default,
lets an agent write drafts. Drafts stay inside the app, are kept in memory only
and are lost when the app closes; nothing is written to your mailbox. This
connector has no code to send email, so nothing is sent through it.

**Triage inbox now** (on the same page) runs only when you press it. It lists
and reads up to 20 recent messages and sorts each one as urgent, routine or
spam. To decide, the app sends the sender, the subject and the first part of the
text to a model running on this computer (Ollama, LM Studio or llama.cpp at a
loopback address), never to a remote or cloud model. When no such model is
found, or its answer is not usable, built-in keyword rules decide instead. The
categories and any draft replies you write are shown in the app and kept in
memory only; they are lost when the app closes. The local audit journal records
each decision as the category, how it was decided and a short reference
derived from a hash of the message identifier, never the subject, sender or
text. The app posts triage results nowhere else and sends no notification
outside the app.

Your password is stored in the operating system's secure storage on this device
and is not written to logs, to the audit journal or to any result. Disconnecting
deletes the saved password and any drafts from this device. It cannot make the
mail server forget a password, so to make an app password stop working, remove
it at your mail provider. What an agent does with the text of a message follows
the runtime and model you chose, as for any other content you give it.

## 3. How we use information

- to authenticate you and secure your account;
- to provide, maintain, and improve the app's functionality;
- to synchronize your data across your devices when you enable cloud sync;
- to keep your web chat history while you are signed in and Cloud services is on;
- to diagnose problems and improve reliability and security.

We do not sell your personal information and we do not use it for advertising.

## 4. Google user data

This section applies if you choose to sign in with a Google account. Pistisai's
use and transfer to any other app of information received from Google
APIs will adhere to the
[Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy),
including the Limited Use requirements. Specifically:

- we use Google account data solely to provide and improve sign-in and the
  user-facing features you request;
- we do not transfer Google user data to third parties except as necessary to
  provide or improve the app, to comply with applicable law, or as part of a merger
  or acquisition;
- we do not use Google user data for advertising;
- we do not allow humans to read Google user data unless we have your consent, it
  is necessary for security, or it is required by law.

## 5. How we store and protect your information

- **On-device:** app content is stored locally on your machine. Desktop and mobile encrypt `local_brain.sqlite` with AES-256 (SQLCipher-compatible) and chat history (`conversations.json.enc`) with AES-256, with keys in the operating system keystore; also protect the volume with your operating system's disk encryption. The Android app opts out of Android system backup, so its data is not copied to cloud backups or to another device during transfer.
- **Authentication:** sign-in is handled by Cloudflare Access; our service stores your email address, account identifier and the profile fields listed in section 2.1, plus the session records in section 2.7. Sign-in tokens copied to a session record are encrypted by our server before they are written to the database.
- **Chat history on our server:** conversations are stored in our database, including message text, only when you are signed in and Cloud services is on (desktop, mobile and web). They are not end-to-end encrypted.
- **In transit:** connections to first-party services use encrypted transport
  (HTTPS/TLS). Private device-to-device connectivity is available via Tailscale.
- **Local hub access:** the desktop hub listens only on this computer by default.
  If you turn on "Remote hub access" in Settings → Connections, it also accepts
  devices on your local network or tailnet; that access is off until you enable
  it and requires a bearer token for every private endpoint.

No method of storage or transmission is completely secure, but we apply reasonable
technical and organizational safeguards appropriate to the data involved.

## 6. Sharing and third parties

We share information only in these limited circumstances:

- **Cloudflare** — to authenticate you when you sign in (Cloudflare Access);
- **Cloudflare Web Analytics** — on the hosted website only, the browser may load `https://static.cloudflareinsights.com` when Web Analytics is enabled for the zone (section 2.8);
- **Google or GitHub** — only if you choose to sign in with that account;
- **Error diagnostics (Sentry)** — crash reports from the app, only if you turn crash reporting on; error reports from our servers when the server operator configures Sentry (section 2.7);
- **Microsoft speech service** — only when you enable Microsoft online speech, the text of replies read aloud with that online voice;
- **Optional cloud model providers (Zhipu, Moonshot, Google Gemini)** — only when you enable cloud LLM providers, a build includes their API key, and you use that provider;
- **Your mail server** — only if you connect a mailbox: your username, password and the requests to list and read your mail, sent over TLS directly from your device to the host you entered (section 2.10);
- **Runtimes and providers you choose** — only the data you direct Pistisai to send to them.

We do not sell, rent, or trade your personal information.

## 7. Data retention and deletion

Content stored locally remains on your device until you delete it or uninstall the
app. You can export or permanently delete on-device agent data from
**Settings → Storage → Local agent data** (local wipe completes in seconds; see
`docs/user-guide/LOCAL_DATA_EXPORT_DELETION.md` for what is removed and how to
verify). The local wipe removes the local database, the encrypted chat history,
the avatar Markdown files described in §2.2 and the app's temporary captures. It
does not delete the chat transcript your agent runtime (for example Hermes)
keeps on the machine where it runs; after a wipe the app no longer imports
messages from before the wipe, but you must clear that transcript in the runtime
itself. For account data held by our authentication provider, you may request
deletion of your account and associated authentication records by contacting us
at the address below; we will delete such data unless we are required to retain
it by law (provider processing target: within a few hours of a verified request).

You can delete your account on our server yourself: a signed-in account can call
the server's account deletion endpoint, which requires you to send an explicit
confirmation phrase and is limited to a few attempts per hour. The app has a
"Delete my account" button for it in General settings, shown only while you are
signed in to a cloud account; it asks you to type the confirmation phrase, needs
Cloud services to be on (it sends nothing while the switch is off), and signs
you out only after the server confirms the deletion. It does not delete data
stored on your device (use "Delete all local data" for that). You can also ask
us to delete your account (see below). Both routes use the server's full deletion, which in one
step removes your account record, your sessions (including any stored sign-in
tokens), subscriptions, conversations and their messages, preferences, usage and
activity records, and tunnel records and their access logs. Security audit
records (the general audit log and the sign-in audit log) are kept for abuse
investigation, but the link to you is removed: the user identifier, IP address,
user agent and details are cleared. Security events that name your account
identifier or email address keep only the event type and time. A deletion you
make yourself leaves one audit record that it happened, without your identity.
Audit and security records are in any case deleted after 90 days (section 2.7).
No automatic deletion period is defined for other server records.

Two rules apply to deletion on our server. First, self-service deletion is
refused while a paid subscription is still active (status active, trialing or
past due, and not already set to end at the period end): the server answers that
you must cancel your paid plan first, the app shows the same message, you stay
signed in, and nothing is deleted. Once the plan is cancelled (or you have none)
the deletion goes ahead. Second, when our administrators delete user accounts
in bulk, the default is the same full (hard) deletion. A soft delete, which only
marks the account as deleted and keeps its data in place, runs only when an
administrator explicitly asks for it; it is not the default.

## 8. Your rights and choices

- access, correct, or delete your account information;
- export or delete your local data from within the app;
- if you signed in with Google, revoke that access at any time via your
  [Google Account permissions](https://myaccount.google.com/permissions);
- turn crash reporting on or off under Settings → General;
- turn spoken replies off if you do not want text sent to Microsoft's speech service;
- cloud model providers (Zhipu, Moonshot, Gemini) are absent unless a build includes
  their API keys; when present, only prompts you route to that provider are sent;
- choose whether to turn on cloud services (Settings → General → "Cloud services", off
  by default) or keep Pistisai fully local. With it off there is no cloud model fallback, no cloud storage, no telemetry, no device registration and no billing call.

## 9. Children's privacy

Pistisai is not directed to children under 13 (or the minimum age of digital
consent in your jurisdiction), and we do not knowingly collect personal information
from them. If you believe a child has provided us with personal information, please
contact us so we can remove it.

## 10. International users

If you access Pistisai from outside the region where our service providers operate,
your information may be processed in other countries. We take steps to ensure
appropriate protections are in place for such processing.

## 11. Changes to this policy

We may update this Privacy Policy from time to time. When we do, we will revise the
"Last updated" date above and, where appropriate, provide additional notice.
Continued use of Pistisai after an update constitutes acceptance of the revised
policy.

## 12. Contact us

If you have questions or requests regarding this Privacy Policy or your data,
contact us at ops@example.com. You can also reach the project at
[github.com/pistisAI/pistisai-app](https://github.com/pistisAI/pistisai-app).
