# Web Content-Security-Policy

The hosted Flutter web app ships one policy in two places that must stay the
same: the `Content-Security-Policy` meta tag in `web/index.html`, and the
`add_header Content-Security-Policy` lines in
`config/nginx/nginx-webapp-internal.conf`. nginx drops inherited `add_header`
values when a location sets its own, so each Flutter `location /` that sets
`Cache-Control` repeats the policy.

The production image is built with:

```bash
flutter build web --release --no-web-resources-cdn --csp --dart-define=BRAND=pistisai
```

`--no-web-resources-cdn` serves CanvasKit from this origin. `--csp` passes
`--csp` to dart2js so the compiled script does not call `eval` or
`new Function`.

## What stays, and why

| Directive | Value that stays | Why |
| --- | --- | --- |
| `script-src` | `'wasm-unsafe-eval'` | CanvasKit and Wasm do not compile without it. `'unsafe-eval'` does not stay: the `--csp` build removes the dart2js `eval` use that used to require it. |
| `script-src` | `https://accounts.google.com` | Google sign-in, when that method is offered. |
| `script-src` | `https://static.cloudflareinsights.com` | Cloudflare's free plan injects its Web Analytics beacon from this host. Removing or rebranding that beacon needs a paid Cloudflare plan, so the host stays. The privacy policy (`docs/governance/legal/PRIVACY.md`, `web/privacy.html`, section 2.8) says the hosted site loads it. |
| `style-src` | `'unsafe-inline'` | The Flutter web engine inserts inline `style` elements (text layout and semantics). A static `index.html` cannot supply the per-request nonce the engine would need to drop this. The splash rules in `index.html` are covered by the same directive. |
| `worker-src` | `blob:` | Flutter starts its web worker from a blob URL. |
| `font-src` | `'self' data:` | No stylesheet loads Google Fonts. `fonts.googleapis.com` and `fonts.gstatic.com` are not in the policy. |
| `connect-src` | brand hosts, loopback, Sentry, Cloudflare Access, `accounts.google.com` | The app talks to those origins. `https://*.gstatic.com` is not included: CanvasKit is local, and a gstatic connect source would reopen the CDN the `--no-web-resources-cdn` build is there to avoid. |

`script-src` does not include `'unsafe-inline'`. The splash removal script is
`web/splash.js`, loaded from this origin.

The compiled engine still contains a default font-fallback base of
`https://fonts.gstatic.com/s/`. A release build served locally did not request
that host. `font-src` does not allow it, so a fallback fetch is blocked
instead of sent.

## Cloudflare free plan

Pistisai's Cloudflare zone is on the free plan. Keep Cloudflare assets,
including `static.cloudflareinsights.com` and Cloudflare Access. Rebranding or
removing the insights beacon is paid-plan work and is not part of this policy.
