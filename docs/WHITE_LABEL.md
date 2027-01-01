# White-label builds

A downstream repository can ship this stack under its own name. Keep the brand files as the only committed difference from upstream `main`. Regenerate the baked brand after each merge.

## Brand folder

Each brand is a directory:

```text
brand/<id>/brand.yaml
brand/<id>/assets/logo.png
brand/<id>/assets/icon.png
```

`brand/pistisai/` is the upstream product. `brand/example/` is a placeholder with no real company behind it. Copy `brand/example/` to `brand/<id>/` and replace the fields.

`brand.yaml` holds the product name, short name, company name, tagline, support email and URL, privacy email, website, app URL, default locale, logo and icon paths, colors, app id, bundle id, Linux application id, executable name, window title, about text, closing line, legal line, copyright lines, repository, docs URL, release URL, and the strings used on the website and desktop metadata.

### Endpoints

A white-label build talks only to its own backend. These fields are required in `brand.yaml` and are compiled into the app:

| Field | Upstream (`pistisai`) | Placeholder (`example`) |
|---|---|---|
| `api_base_url` | `https://api.pistisai.app` | `https://api.example.com` |
| `ws_endpoint` | `wss://api.pistisai.app/ws` | `wss://api.example.com/ws` |
| `tunnel_ssh_url` | `wss://api.pistisai.app/ssh` | `wss://api.example.com/ssh` |
| `streaming_base_url` | `https://streaming.pistisai.app` | `https://streaming.example.com` |
| `admin_center_url` | `https://admin.pistisai.app` | `https://admin.example.com` |
| `url_scheme` | `pistisai` | `example` |
| `access_team_domain` | `pistisai.cloudflareaccess.com` | empty |
| `access_aud` | audience of the app's Access application | empty |

`app_url` decides which host opens the app instead of the marketing page. Desktop callbacks use `<url_scheme>://` and `<app_id>://`. The Cloudflare Access team domain and audience are public values; `--dart-define=CF_ACCESS_TEAM_DOMAIN=...` and `--dart-define=CF_ACCESS_AUD=...` override them for one build.

The bake also writes the web Content-Security-Policy `connect-src` hosts (every subdomain of `website_domain`, plus the API host when it sits elsewhere) and renders `web/install.sh` and `web/install.ps1` from `releases_url`, `repository_url`, and `artifact_prefix`.

The API behind `api_base_url` must allow the brand's web origins. For `services/api-backend`, set `ADDITIONAL_CORS_ORIGINS` (comma-separated) and the brand's own `CF_ACCESS_AUD`.

The default locale is applied only when `lock_locale` is `true`. The upstream brand leaves it `false` and does not set `locale` or `supportedLocales`, so Material resolution stays as it was. A locked brand sets its locale and loads Flutter's French and English localizations.

Logo and icon paths must be listed under `flutter: assets:` in `pubspec.yaml` (a directory entry per brand folder).

## Build

From the repository root:

```bash
tool/brand.sh <id>
flutter build linux --dart-define=BRAND=<id>
```

Use `apk`, `web`, `windows`, or `macos` the same way. `tool/brand.sh` with no argument bakes `pistisai`.

For the web image, pass the brand and its licence to Docker:

```bash
docker build -f Dockerfile.web --build-arg BRAND=<id> \
  --secret id=brand_licence,src=<id>.licence -t <id>-web .
```

The script writes the brand into the Flutter app and into the window title, Android display name, macOS product name, Linux desktop `Name`, Windows version info, installer display name, web title, and the privacy and terms pages. `--dart-define=BRAND=<id>` must match the id you just baked. A define on its own does not change copy.

### Paid whitelabel brands

The upstream brand (`pistisai`) and the `example` placeholder bake freely. **Every other brand is a paid whitelabel and requires a licence.** `tool/brand.sh` refuses to bake a non-upstream brand without one.

A downstream deployment can rename this product for Québec, with its own brand files, READMEs and deploy targets. Those configurations are maintained outside this public repository. Acme and Northwind are fictional examples.

```bash
python3 tool/issue_licence.py \
  --key /path/to/private.key \
  --brand acme --licensee "Acme Labs" \
  --expires 2027-12-31 --seats 5 \
  --out acme.licence

tool/brand.sh acme --license acme.licence
flutter build linux --dart-define=BRAND=acme
```

The licence is an Ed25519-signed JSON document. The public key is embedded in `lib/brand/brand_licence.dart`; the private key stays with the licensor and never enters the repository. Verification is offline — no server call. A licence that is missing, tampered with, for another brand, or expired makes the bake exit non-zero (`65` invalid, `66` missing).

Only the *bake* is gated. A binary produced from a licensed build can still be redistributed; closing that needs runtime entitlement, which is not implemented.

After merging upstream `main`, run `tool/brand.sh <id>` again before building. Do not hand-edit the generated files (`lib/brand/active_brand.g.dart`, `linux/runner/brand_config.h`, `windows/runner/brand_config.h`, `macos/Runner/Configs/Brand.xcconfig`, `android/app/src/main/res/values/brand_strings.xml`).

## Release and update overrides

`scripts/release/create_github_release.sh`, `scripts/powershell/Upload-GitHubReleaseAssets.ps1`, and `scripts/release/check_for_updates.ps1` publish a GitHub release or check for one. They are not part of the Flutter bake. A rebrand of this same product points them at its own repository. These variables do not add a second application layer.

| Variable | Default | Role |
|---|---|---|
| `PISTISAI_GITHUB_OWNER` | `pistisAI` | GitHub owner for release upload and update checks |
| `PISTISAI_GITHUB_REPO` | `pistisai-app` | GitHub repository name |
| `BRAND` | `pistisai` | Brand id whose `brand.yaml` is read when the owner or repo variable is unset |

The owner and repo variables win when they are set to a GitHub slug (`A-Z`, `a-z`, `0-9`, `.`, `_`, `-`). Any other value is ignored, so it does not block `repository_label`. Otherwise the scripts read `repository_label` (`owner/repo`) from `brand/<id>/brand.yaml` when that file is present, then fall back to `pistisAI/pistisai-app`. Keep `repository_label` aligned with `repository_url`. The update script also runs from an install directory, where the brand file is absent, so a rebrand sets the two variables in that environment. Pass `--print-target` or `-PrintRepository` to print the resolved `owner/repo` before publishing.

Logo and icon files for a brand stay under `brand/<id>/assets/`.

## Not switched yet

These stay as they are in upstream. The brand file records some of them so a later build can pick them up. The current build does not rename them:

- Dart package name `pistisai`, and type names that include it
- Linux binary name `pistisai` (`linux/CMakeLists.txt` `BINARY_NAME`) and Windows `Pistisai.exe`
- Linux `APPLICATION_ID` (`app.pistisai.pistisai`) and the Flatpak / AppStream component id
- Android `applicationId` (`app.pistisai.app`)
- macOS `PRODUCT_BUNDLE_IDENTIFIER`
- Hub path `GET /api/pistisai/hub`
- Hermes platform id `pistisai`, the Hermes plugin id, and the on-disk Hermes package directory
- The local data directory `Pistisai`
- Desktop `StartupWMClass` (left to the GTK runner; brand rewrite here would only match brands whose `linux_application_id` is also the window class)
- Kubernetes namespaces, package manifests, and internal log lines
- The source filenames of the rebranded artifacts: `linux/app.pistisai.desktop`, `assets/linux/pistisai.desktop`, `linux/com.Pistisai.Pistisai.metainfo.xml`, `windows/installer/Pistisai.iss`

`executable_name`, `app_id`, `bundle_id`, and `linux_application_id` in `brand.yaml` are stored for the brand. Only the user-facing window title, launcher label, and installer display name are rewritten today. Download links in the app use `releases_url` and `artifact_prefix`. The Linux and Windows launch instructions still name the binaries this build emits (`pistisai` and `Pistisai.exe`). The macOS quarantine hint uses the product name, which `Brand.xcconfig` applies as `PRODUCT_NAME`. Upstream release files are still published with the upstream artifact names until a brand publishes its own.

## Switched by the bake (#1586)

The white-label bake now drives the artifact-naming half of the binary rename, so a Linux install drops `<executable_name>.desktop` and a Windows installer emits `<executable_name>.exe` for any brand — upstream `pistisai` is unchanged byte-for-byte:

- `linux/runner/brand_config.cmake` (generated) exposes `BRAND_BINARY_NAME`, `BRAND_APPLICATION_ID`, `BRAND_DESKTOP_FILE_NAME`, `BRAND_PRODUCT_NAME`, `BRAND_ARTIFACT_PREFIX`, and `BRAND_URL_SCHEME`. `linux/CMakeLists.txt` `include`s it, then sets `BINARY_NAME`, `APPLICATION_ID`, and the install `RENAME` from those values; the `BRAND_PRODUCT_NAME` / `BRAND_ARTIFACT_PREFIX` / `BRAND_URL_SCHEME` fields feed `scripts/packaging/build_appimage.sh` so a whitelabel AppImage is named `Example-Linux-<ver>-x86_64.AppImage`, lands under `/opt/example` instead of `Pistisai.AppDir`, and registers `x-scheme-handler/example` instead of `x-scheme-handler/pistisai` (#1598).
- `linux/runner/brand_config.h` (generated) exposes `BRAND_BINARY_NAME`, `BRAND_APPLICATION_ID`, and `BRAND_DESKTOP_FILE_NAME` so the C/C++ side sees the same values.
- `applyDesktopName` rewrites `Icon=` and `Exec=` to the brand's `executable_name` while preserving the source line's trailing args, so `Exec=pistisai` and `Exec=pistisai %u` both stay byte-stable for upstream. The same function rewrites `MimeType=x-scheme-handler/pistisai;` to `x-scheme-handler/<brand.urlScheme>;` so the bundle's `share/applications/<brand>.desktop` registers the brand's URL scheme — without this rewrite a baked brand keeps advertising the upstream scheme and `<brand>://...` URLs do not open the app (#1598).
- `applyMetainfo` rewrites `<id>`, `<launchable>`, and `<binary>` (in addition to the existing `<name>` / `<summary>` / `<developer_name>` / `<description>` fields) so `linux/com.Pistisai.Pistisai.metainfo.xml` declares the brand's `linux_application_id` and `executable_name`. For upstream `pistisai` the legacy `com.Pistisai.Pistisai` literals go away and the new values match the brand config (`<id>app.pistisai.pistisai</id>`, `<binary>pistisai</binary>`).
- `applyInstallerTemplate` rewrites `scripts/packaging/installer-template.sh` so the installer a brand ships to end users points at the brand's `product_name` / `executable_name` / `url_scheme`. The desktop entry it writes reads `Name=Example`, `Exec=.../Example %u`, `Icon=example`, `StartupWMClass=Example` for the example brand; the upstream bake is byte-identical.
- `windows/runner/brand.iss` (generated) exposes `BRAND_EXE_NAME`; `windows/installer/Pistisai.iss` `#include`s it, then `MyAppExeName` resolves to `{#BRAND_EXE_NAME}` so the installer emits `<executable_name>.exe`.
- `windows/runner/brand_config.h` (generated) exposes the same `BRAND_EXE_NAME` so the C/C++ side sees it.

The remaining gap is the binary itself: `linux/CMakeLists.txt` sets `BINARY_NAME` from the brand but Flutter still wires it the same way it did when the value was a literal, and the Windows target name in `windows/runner/` follows the same hand-edited pattern. Until those follow the brand values, only the file names and installer display name move — the launched binary stays `pistisai` / `Pistisai.exe`. The source filenames (see "Not switched yet") are still upstream-named and would need a separate `git mv` plus workflow / script / test updates to follow the brand.

## Check a build

CI bakes `example`, builds the web app, and runs:

```bash
tool/brand_leak_check.sh build/web
```

The check fails when the build still contains an upstream host (`*.pistisai.app`), the upstream repository link, the `pistisai://` scheme, or the upstream product name. Run it on your own brand's web build before you deploy. A hit means a value is hardcoded instead of read from `brand.yaml`. The lowercase package and plugin id `pistisai`, the Windows binary name, and the upstream licence text in `NOTICES` are allowed.
