# Deployment

## Runtime Model

TorrentCore is currently deployed on macOS through per-user `LaunchAgents`.

Managed components:

- `TorrentCoreService`
- `TorrentCore.WebUI2` (desktop browser UI)

The legacy Blazor `TorrentCore.WebUI` is retired. Its source, app bundle, deploy scripts, and LaunchAgent template
have been removed. The managed installer and `install-launch-agents.zsh all` remove a remaining `com.torrentcore.webui`
LaunchAgent; see [Legacy WebUI Retirement](#legacy-webui-retirement).

Service, WebUI2, and Native UI each have their own version and build (operator, 2026-12-04): Service `1.5.0` build
`22`, WebUI2 `1.0.0` build `22`, Native `1.12.2` build `31`. Every DMG gets new numbers for the components it changes;
an enhancement raises the minor version and a bug fix the patch version. Build `16` was the first release without the
legacy WebUI; `1.0.0` build `17` was the last shared Service/WebUI2 identity.

Ship Service and Native together when the Service adds a response field. Native's generated API client is built from
`openapi.json`, which marks many data shapes as allowing no unknown fields, so an older Native fails to read a newer
Service's reply for that shape (seen on Test 2026-12-06: Native `1.6.0` could not open Trackers against Service `1.3.0`,
which adds the tracker `Address`). A newer Native reads an older Service's reply when the new field is optional.

Launch agent labels:

- `com.torrentcore.service`
- `com.torrentcore.webui2`

Installed plists:

- `~/Library/LaunchAgents/com.torrentcore.service.plist`
- `~/Library/LaunchAgents/com.torrentcore.webui2.plist`

Managed app launchers:

- `~/Applications/TorrentCore/TorrentCoreService.app/Contents/MacOS/TorrentCoreService`
- `~/Applications/TorrentCore/TorrentCoreWebUI2.app/Contents/MacOS/TorrentCoreWebUI2`

The immutable framework-dependent runtimes live inside those bundles. Mutable configuration and state remain under
`~/TorrentCore/Service` and `~/TorrentCore/WebUI2`; retained legacy runtime files in `Service` are inactive after app
cutover. WebUI2 stores browser connection profiles under
`~/TorrentCore/WebUI2/Config/browser-connections/`; deployments preserve that entire directory and an
existing `~/TorrentCore/WebUI2/appsettings.json` byte-for-byte. Recovery restores their backed-up state.

## Target Layout

```text
~/TorrentCore/
├── Service/
│   ├── appsettings.json
│   └── version.json
├── WebUI2/
│   ├── appsettings.json
│   ├── Config/browser-connections/   # host-local browser profiles
│   └── version.json
├── Scripts/
│   ├── install-launch-agents.zsh
│   ├── ManageTorrentCoreLaunchAgents.zsh
│   ├── agentstatus.zsh
│   ├── torrentcore.env
│   └── ...
└── Logs/
```

## Deploy Scripts

Run from the repo root on a machine that has the repo, `dotnet`, `rsync`, and access to the target path:

```bash
./Scripts/deploy-service-intel.zsh
./Scripts/deploy-all-intel.zsh

./Scripts/deploy-service-arm.zsh
./Scripts/deploy-all-arm.zsh
```

Rules:

- deploy scripts are repo-side publish-and-copy scripts
- runtime scripts should be executed on the machine actually hosting TorrentCore
- `--restart` is only valid when the deploy command runs on the same host as the runtime

The Test environment uses `deploy-all-intel.zsh` to publish and copy Service and WebUI2 for `osx-x64`. WebUI2 is copied to the target `WebUI2` directory; its `Config` directory and existing `appsettings*.json`
are preserved. New settings files are supplied only when absent. With `--restart` on the Test host, the
install-and-restart sequence includes `com.torrentcore.webui2`, using the flat `WebUI2/TorrentCore.WebUI2`
executable and port `7510` unless overridden in `torrentcore.env`. This does not add Intel support to the combined DMG. `deploy-all-arm.zsh` publishes only the Service; Arm64 hosts
receive WebUI2 through the combined DMG.

Platform defaults:

| Target | Runtime | Mode |
|---|---|---|
| Intel Mac | `osx-x64` | framework-dependent |
| Arm Mac | `osx-arm64` | framework-dependent |

## Direct-Distribution Service DMG

The Service/WebUI2 deployment DMG remains framework-dependent and preserves the current per-user layout. Release
construction Developer ID-signs both .NET apphosts with Hardened Runtime, a secure timestamp, and the required JIT
entitlement. The apphosts also receive the library-validation exception required for Developer ID-signed executables to
load Microsoft's separately signed shared .NET runtime. Native Mach-O dependencies such as `libe_sqlite3.dylib` are
signed separately before the final DMG is signed, notarized, stapled, and verified. This does not make the deployment
self-contained and does not change the target directory layout or LaunchAgent commands.

The flat signed deployment payload keeps `Service/TorrentCoreService` as the public LaunchAgent path. Each path now contains a component-specific native supervisor launcher with a unique Mach-O UUID;
the original framework-dependent apphost remains beside it with an `.apphost` suffix and retains the required .NET
entitlements. The launchers forward termination signals and return the helpers' exit status without changing working
directories or configuration lookup. They hold stop signals while the helper is being created, so an early stop still
reaches the helper instead of leaving it running outside launchd.

`api/host/status` identifies a Service build with both `serviceVersion` and optional `serviceBuild`. The build value is
the full Git commit embedded in the Service assembly. WebUI2 and the native macOS dashboard show its first 12 characters
so an operator can correlate the active process with the deployment snapshot's `release.gitSha`.

The direct-email acceptance path must retain macOS quarantine. On the target Mac, mount the attachment and complete the
normal Terminal-based `plan`, `dry-run`, `apply`, and `verify` sequence without clearing extended attributes. The Tom
manifest keeps the former xattr compatibility policy disabled while this release workflow is proven.

## Arm64 Service App Bundle

`Scripts/ServiceApp/build-macos-service-app.zsh` publishes and packages the background-only Arm64
`TorrentCoreService.app`. The immutable framework-dependent Service runtime, packaged defaults, and static publish
content live under `Contents/Resources/Runtime`; app-specific deployment resources live under
`Contents/Resources/Deployment`. The launcher executes the helper from the bundle but uses `~/TorrentCore/Service` as
the working/configuration directory. An existing `Service/appsettings.json` is never overwritten; a fresh installation
receives the packaged default. The installed `Service/version.json` is updated to the app release metadata. SQLite,
MonoTorrent cache, download data, category paths, and callback state remain at their existing external locations.

The bundle identity is `com.conadv.torrentcore.service`, while the LaunchAgent label remains
`com.torrentcore.service`. The embedded installer associates those identities, binds the Service to
`http://0.0.0.0:7033` by default, and changes only the Service LaunchAgent. Do not run it merely to build or inspect an
app, because it boots out and replaces the active Service agent. Slice 8 owns the supported DMG install/rollback path.

The builder uses the normal `dotnet publish` restore for `net10.0/osx-arm64`, so it does not depend on cached
restore assets from an earlier Intel or ARM build. No separate restore command is required. Build an unsigned proof:

```bash
./Scripts/ServiceApp/build-macos-service-app.zsh \
  --output-bundle /private/tmp/TorrentCoreService-proof/TorrentCoreService.app
```

For a Developer ID proof, add the exact keychain identity:

```bash
./Scripts/ServiceApp/build-macos-service-app.zsh \
  --output-bundle /private/tmp/TorrentCoreService-signed/TorrentCoreService.app \
  --signing-identity 'Developer ID Application: Dick Kluis (5GRR76N48V)'
```

The signed verifier checks the complete nested code tree, Team ID, Hardened Runtime, timestamps, .NET JIT and shared
runtime entitlements, native dependencies, architecture, bundle metadata, launcher/helper UUID separation, and absence
of mutable TorrentCore data. Run signing verification outside the filesystem sandbox as required by repository policy.

## Combined Service/WebUI2 And Native-UI DMG

Tom's installation target is **toms-mac-mini-1**, following the operator's 2026-11-05 single-system decision.
The VM is deprecated; future Tom package metadata and runbooks name the mini. TVMaze, Transmission, TorrentCore,
and SafariAcquisitionAgent will all run there, with VolumeMountMonitor remaining disabled in TVMaze's configuration.
This target update does not migrate an installed system. During the operator-controlled move, preserve TorrentCore's
database/runtime state, download paths, `torrentcore.env`, and WebUI2 connection profiles;
reconcile completion callbacks and service endpoints with the mini. Existing VM records remain historical evidence,
not installation proof for the mini. Current package commands and their approval/order requirements are unchanged.

The combined DMG builder and managed-app deployer live under `Scripts/ServiceAppDMG`; they have no runtime dependency on the
TVMaze repository and require no machine `live.json` manifest. Generation requires an installation target (`Dick`,
`Tom`, or `Shared`) and a CPU choice. Every artifact name carries the lowercase installation segment; Shared packages
remain reusable across installations. Installation paths come from the current user's home; only the guided installer
checks the Mac's name (see [Guided Installation](#guided-installation)), and apply requires the existing `~/TorrentCore` and `~/TorrentCore/Service` structure. New releases contain
the Service and WebUI2 payloads under `payload/osx-arm64`, the signed native UI at the mounted root as `TorrentCore.app`,
and an `Applications` link to `/Applications`. The deployer refuses non-Arm64 hosts and never installs or controls the
native UI.

Artifacts are named `TorrentCore.<YYYY.MM.DD>.<installation>.<release-name>`, for example
`TorrentCore.2026.11.18.shared.cleanup-and-bug-fixes` or `TorrentCore.2026.11.18.dick.<release-name>`. That one
name is used for the staging directory, DMG, DMG volume, archive ZIP, and the `releaseId` in `release.json`;
releases built before 2026.11.18 keep their older `TorrentCore-torrentcore.<date>...` names. A release is always staged first as a complete
directory under `Deployments/TorrentCore-Deployments/<installation>`. The staged directory contains `README.md`,
`README.pdf`, `Runbook.md`, `Runbook.pdf`, `plan.zsh`, `dry-run.zsh`, `backup.zsh`, `apply.zsh`, `verify.zsh`,
`release.json`, both managed app payloads, package-root `RuntimeScripts/` helpers, and the native UI app. A stage-only command retains it for inspection.

From clean committed source, stage the release package first:

```bash
./Scripts/ServiceAppDMG/stage-release-package.zsh \
  --installation Shared \
  --cpu arm \
  --release-name deploy-patches \
  --date 2026.08.14 \
  --notes "Apply the shared TorrentCore deployment packaging corrections." \
  --require-pdf
```

Inspect that saved directory before building its DMG. After approval, create the DMG from the exact saved package:

```bash
./Scripts/ServiceAppDMG/build-package-dmg.zsh \
  --package-root /Volumes/CA-Desktop-HD-2/Development/Deployments/TorrentCore-Deployments/Shared/TorrentCore.2026.08.14.shared.deploy-patches
```

After a DMG passes signing, notarization, stapling, final-path signature, Gatekeeper, image, and checksum verification,
the builder creates and verifies the sibling `<package-root>.zip` and then removes the staged directory. A failure
before archive verification leaves the directory intact; if directory removal fails, the verified ZIP remains
recoverable. An existing archive causes a collision failure and remains untouched unless the operator supplied
`--clean`; replacement then occurs atomically only after the new temporary archive verifies. Restore the ZIP to its
original package directory before using the standalone builder to rebuild a DMG, and supply `--clean` to replace the
prior verified ZIP. For one-time cleanup of an older inactive staging directory without a DMG, use the local
`archive_release_package.py --package-root <path> --archive-staging-only --apply`; release builders do not use that
maintenance mode.

`release-service-app-dmg.zsh` remains the normal all-in-one driver when prior inspection is not required. It performs
the same staging, verified DMG creation, and package archiving. Use `--installation Dick`,
`--installation Tom`, or `--installation Shared` with `--cpu arm` as appropriate. `--cpu intel` is explicitly refused
by the current Arm-only tooling.

The default DMG output directory is `/Volumes/CA-Desktop-HD-2/Development/Deployments/DMGs`. DMG construction signs
the DMG, submits it through the existing `TorrentCore-notary` profile, staples it, and performs signature, entitlement,
Gatekeeper, stapler-ticket, disk-image, checksum, and architecture verification outside the filesystem sandbox.
`TorrentCore.app/Contents/Resources/version.json` records native UI version, build, Git SHA, build time, and runtime.
The package `release.json` records all managed-app checksums, the short change description, and the manual
`/Applications/TorrentCore.app` target.

The Service version is set in `TorrentCore.Service.csproj` (reported by `api/host/status`) and, with its build, in the
Service app build, package, and verify scripts under `Scripts/ServiceApp`. The WebUI2 version and build are set in the
WebUI2 app scripts under `Scripts/WebUI2App`. Staging reads each app's version and build from its built bundle into its
own `managedApps` entry in `release.json`; there is no shared managed-app version. Verify requires the running Service
to report the package's Service version. Native `TorrentCore.app` uses its own explicit Release
`MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` from the `TorrentCoreMac` Xcode target (currently `1.12.2`, build `31`).
Staging stops if those values cannot be read or validated; it never substitutes the managed-app identity.
The Native builder, package `nativeUi` metadata, and generated README all use that Native identity.

WebUI2 binds to LAN port `7510` by default. `TORRENTCORE_WEBUI2_URLS` in the host-local `Scripts/torrentcore.env` can override that binding.
New releases include updated operator helpers under package-root `RuntimeScripts/`, which the managed installer backs up
and installs without replacing `torrentcore.env`. WebUI2's bundled installer renders its LaunchAgent. The DMG builder and deployer reject a package that
still lists `managedApps.webUi` or lacks `managedApps.webUi2`; older packages carry their own older deployer.

Release records (DMG checksums, notarization IDs, and acceptance notes) are kept in
[archive/deployment-release-history.md](archive/deployment-release-history.md).

From the mounted DMG, begin with:

```bash
./plan.zsh
./dry-run.zsh
./backup.zsh
./apply.zsh
./verify.zsh
```

Plan and dry-run do not write files or deployment state and do not control launchd. `apply.zsh` supplies the required
confirmation argument. It verifies both source apps before stopping anything, creates one
compressed backup under `~/TorrentCore/.backups`, stages and replaces both managed apps, retires any legacy WebUI,
preserves the external working directories and browser connection profiles, installs their LaunchAgents and operator
helpers, and verifies Service API health/version, the WebUI2 endpoint, that ports `7033` and `7510` (or the
`torrentcore.env` overrides) belong to the launchd-tracked process or its child, and legacy WebUI removal. VPN Disabled,
Ready, and Degraded are valid outcomes when API health is successful. Right after a start the Service is `Checking`
(confirming the VPN) and then `Activating` (loading its torrents); apply and verify read its state again for up to 120
seconds until it settles (2026-12-06: Production stayed `Activating` past the single read three times). Deployment state
and history live under
`~/TorrentCore/.deploy`.

A confirmed apply prints timestamped progress on stderr; its normal output is unchanged. It names each step as it
starts and finishes, with its duration: package checks, each backup item (or that it was not present), stopping each
LaunchAgent (or that it was not loaded), staging and replacing each app, legacy WebUI retirement, runtime helpers, each
app's installer, and each verify check (signatures, LaunchAgents, unchanged settings, Service health, version and VPN
state, WebUI2, and both port owners). A long step prints `Still working` about every 15 seconds. A failure names the
active step. Success ends with the total time and a reminder to run verify. Dry-run, the order of steps, timeouts,
history, and rollback are unchanged.

After combined verify succeeds, quit an existing TorrentCore UI, drag the mounted `TorrentCore.app` onto the mounted
`Applications` link, select **Replace** when prompted, and launch the updated UI to confirm its Dashboard connects to
the Service. This manual drag is the only native UI installation path in the combined DMG. The managed installer does
not copy, replace, back up, roll back, or verify `/Applications/TorrentCore.app`.

### Guided Installation

New DMGs include `./guided-install.zsh` at the DMG root; existing DMGs are unchanged. Run it in an interactive Terminal
as the target user, without sudo. A Dick package runs only on `CA-Desktop` and a Tom package only on
`toms-mac-mini-1` (or `Tom-Host`); a Shared package runs on any Arm64 Mac. It follows the Runbook: Plan, Dry-run,
Backup, Apply, Verify, then the Native UI drag and the Dashboard check, which the operator confirms.

Choose **Start at the first step** or **Choose which step to run next**; earlier steps are neither run nor marked
completed. Each command needs an explicit `y` and shows its output and apply progress live. A step passes when its
command exits with success; `n`, end of input, interruption, or a failure stops the sequence and names the step to
choose next. After a failed or interrupted apply it says the apply may have made changes. It never retries, rolls back,
or restarts anything. Passed steps are green and failures red in Terminal only. Each session's complete output is kept
in a private folder under `~/TorrentCore/.deploy/guided/`. `install.zsh` and the step helper scripts are unchanged.

Legacy flat Service runtime files remain in place but inactive after app cutover. The updated
`install-launch-agents.zsh` delegates to the bundled app installers when managed apps are present.

## Legacy WebUI Retirement

The legacy Blazor WebUI (`TorrentCoreWebUI.app`, LaunchAgent `com.torrentcore.webui`, port `7053`) is retired in favor of
WebUI2 and the native macOS app.

- Combined DMG `apply` backs up the legacy app, LaunchAgent, `~/TorrentCore/WebUI`, and the
  `Scripts/com.torrentcore.webui.plist` helper when present, then stops and removes the LaunchAgent, app, and helper.
  `verify` fails while the legacy LaunchAgent is installed or loaded.
- `~/TorrentCore/WebUI` (including any `Config/service-connection.json`) is left in place; delete it manually once
  the backup is no longer needed.
- Combined DMG `rollback` restores the legacy app and LaunchAgent from the same backup.
- On flat-layout hosts, `install-launch-agents.zsh all` boots out and removes a remaining `com.torrentcore.webui`
  LaunchAgent. Intel `deploy-all-intel.zsh` no longer publishes or syncs `~/TorrentCore/WebUI`.

## Launch-Agent Management

Install managed agents (WebUI2 is included when its app is installed):

```bash
cd ~/TorrentCore/Scripts
./install-launch-agents.zsh all
```

Install only one:

```bash
./install-launch-agents.zsh service
./install-launch-agents.zsh webui2
```

Explicit control:

```bash
./ManageTorrentCoreLaunchAgents.zsh start all
./ManageTorrentCoreLaunchAgents.zsh stop all
./ManageTorrentCoreLaunchAgents.zsh restart all
./agentstatus.zsh
```

`install-launch-agents.zsh` renders the plists, validates them, bootstraps them, and starts the selected agents. It
then waits up to 60 seconds for each agent's port and fails, naming the process, when the port is held by a process
outside the launchd-tracked process tree.

Start-up and priority rules (UI-001 slice 1, as TVMaze slice 10d):

- Service and WebUI2 LaunchAgents use `ProcessType` `Standard` (shown as `pri 20` by `ps -o pri`), without
  `LowPriorityIO`. `Background` (`pri 4`) limited them to efficiency cores.
- Every install path starts a service once: `bootstrap` already starts a `KeepAlive`/`RunAtLoad` job, so it is followed
  by a plain `kickstart`, which starts the job only when it is not running. `kickstart -k` is used only to restart a job
  that was already loaded (`ManageTorrentCoreLaunchAgents.zsh restart` and the Service's remote restart).
- A process outside launchd that holds `7033` or `7510` makes every later launchd start fail to bind while the health
  check still passes against the stale copy. DMG apply and verify and `install-launch-agents.zsh` fail and name that
  process; review it before stopping it.

## Environment Overrides

Create a host-local runtime file:

```bash
~/TorrentCore/Scripts/torrentcore.env
```

Useful overrides include:

- `TORRENTCORE_DEPLOY_BASE_INTEL`
- `TORRENTCORE_DEPLOY_BASE_ARM`
- `TORRENTCORE_ASPNETCORE_ENVIRONMENT`
- `TORRENTCORE_SERVICE_URLS`
- `TORRENTCORE_WEBUI2_URLS`

Real deployed hosts should use `torrentcore.env` instead of relying on built-in script defaults.

## Network Model

TorrentCore is currently intended for a trusted local network.

Rules:

- no public internet exposure
- no TLS/certificate management in this slice
- the service API must be reachable from the WebUI2 host and native clients
- WebUI2 may be LAN-exposed

Default ports:

| Component | Default HTTP Port |
|---|---:|
| `TorrentCore.Service` | `7033` |
| `TorrentCore.WebUI2` | `7510` |

Repo defaults stay on `localhost` for normal development. LAN binding is a deploy-time concern.

## Remote Service Restart

WebUI2 (Service Settings) and the native macOS app expose a `Restart Service` action.

Rules:

- the browser does not call `launchctl` directly
- the service schedules its own restart
- the scheduler targets the supported `com.torrentcore.service` label; `XPC_SERVICE_NAME` is used only to verify that
  the managed helper is running under launchd because the native supervisor arrangement reports the helper name as `0`
- a short outage window is expected
- manual browser refresh may still be needed if reconnect does not settle cleanly

Use that restart action for normal remote restarts.
Use the local runtime scripts when you need explicit host-side control.

## Service API And Swagger

The service exposes Swagger UI and the OpenAPI v1 document in Development, Integration, and Production:

```text
http://<torrentcore-host>:7033/swagger
http://<torrentcore-host>:7033/swagger/v1/swagger.json
```

Swagger exposes existing mutation operations through an interactive UI. It does not provide authentication or TLS.
Keep the service bound to the trusted LAN/VPN boundary and do not expose it directly to the public internet.

## Logs And Status

Runtime logs:

- `~/TorrentCore/Logs/TorrentCore.Service.launchd.out.log`
- `~/TorrentCore/Logs/TorrentCore.Service.launchd.err.log`
- `~/TorrentCore/Logs/TorrentCore.WebUI2.launchd.out.log`
- `~/TorrentCore/Logs/TorrentCore.WebUI2.launchd.err.log`

Production console logging uses a `Warning` baseline for the Service, so routine framework information does not
flood the launchd files. TorrentCore code does not use `ILogger`; operator-visible events and failures go to the SQLite
activity log. Development retains an `Information` baseline. Framework console
entries include UTC timestamps. The Service also writes a timestamped stderr marker before an unhandled process
exception terminates it; launchd may append the runtime's untimestamped stack trace immediately afterward.
These thresholds do not change the Service's persistent SQLite activity-log levels.

Launchd appends to the configured files and does not truncate existing content when a new build is installed. Archive
an oversized historical file only while its agent is stopped; changing its path while the process is running leaves
the process writing through its existing open file handle.

Script logs:

- `~/TorrentCore/Logs/LaunchAgents.console.log`
- `~/TorrentCore/Logs/LaunchAgents.errors.log`

Basic checks:

```bash
./agentstatus.zsh
curl http://127.0.0.1:7033/api/health
curl -I http://127.0.0.1:7510/
```

## Native macOS App Release

The native app is released separately from the Service and WebUI2 deployment. It is a direct-download,
Developer ID-signed and Apple-notarized DMG for Apple Silicon Macs running macOS 26 or later. Building or installing
the app does not deploy, restart, or modify the Service or WebUI2.

Current source release identity (installed/released versions require separate assessment):

| Item | Value |
|---|---|
| App bundle identifier | `com.conadv.TorrentCore.mac` |
| Apple Developer Team ID | `5GRR76N48V` |
| Current version | `1.12.2` |
| Current build | `31` |
| Standalone script default DMG | `/Volumes/CA-Desktop-HD-2/Development/Deployments/DMGs/TorrentCore-macOS-App-0.8.0.dmg` |

The first 0.1.0/build 1 artifact was accepted by Apple and stapled on July 26, 2026. Its SHA-256 checksum is
`adda66f813b45ea54afee388f991635bd0c221fd3c182e2e0fd95a533aa0a82c`.
The 0.2.0/build 2 upgrade candidate was accepted and stapled the same day under notarization submission
`f6dd6d0f-fa7e-4b5c-9260-2387f7cdecfd`. Its SHA-256 checksum is
`26fd5d1b3d4ce2d1a92834f56aea68a8842b75a9a8ed061c994e535dc2e78bd2`.
Installation over 0.1.0 passed operator upgrade acceptance on July 26, 2026.
The 0.2.1/build 3 macOS 27 compatibility hotfix was accepted and stapled under notarization submission
`72257d2e-d315-40dc-a315-71530bfdd9af`. Its SHA-256 checksum is
`6ab13ffc94fdef761b39a31f575bbff7b3636c1e5f8cde6c84c6ff8b1653079d`.
The 0.3.0/build 4 UI-refinement update was accepted and stapled on July 27, 2026 under notarization submission
`cea84cc3-1f89-49fa-9766-8c12dd6cd597`. Its SHA-256 checksum is
`eec8762805329edbe626b425484e57ef20b0c8335836aa60ca7422dc611e3f27`.
Installation over 0.2.x worked normally on a separate Apple Silicon macOS 26 system. On CA-Dick-MBA running macOS 27,
saving a connection exposed a repeatable SwiftUI/AppKit split-view constraint abort that persisted after downgrading
to 0.2.1 because the saved profile and UI state were retained. Launching Dashboard while bypassing window restoration
recovered the installation without deleting the saved connections. Acceptance of the subsequent stable-layout fix
remains pending.
The 0.3.1/build 5 stable-layout update was accepted and stapled on July 27, 2026 under notarization submission
`d0ee05c1-d3a0-4434-9314-94ba3f841cd5`. Its SHA-256 checksum is
`b4c746f3fa62c0cf47af52e9b3bc324de6239754ef4e4d58ae74a19ce14bb87d`. The copied DMG passed code-signature,
stapler-ticket, disk-image, Gatekeeper, and checksum verification. Separate-Mac installation-over-0.3.0 acceptance,
especially saved-connection startup on macOS 27, remains pending.
The 0.4.0/build 7 maintenance and filtering update was accepted and stapled on July 28, 2026 under notarization
submission `b55e898b-b73d-4ff0-b3ad-0b3a1563d373`. Its SHA-256 checksum is
`74e8325562a90bafa9a1a982b881c6d75a92c34166dc88acfb2e0c43e74459c8`. The copied DMG passed code-signature,
stapler-ticket, disk-image, Gatekeeper, and checksum verification.
The 0.4.1/build 8 native app-icon update was accepted and stapled on July 29, 2026 under notarization submission
`a53db386-2133-4910-be77-4354fea77089`. Its SHA-256 checksum is
`acb507af743172642d0440a59e61a46dd5c95bccb1606279ace35e7e57c7f835`. The copied DMG passed code-signature,
stapler-ticket, disk-image, Gatekeeper, and checksum verification.
The 0.5.0/build 9 metadata-admission and recovery update was accepted and stapled on August 5, 2026 under notarization
submission `d6626a01-99ce-4569-8814-951caecda675`. Its SHA-256 checksum is
`c4e85a26bf349146d69f6764d88e3f68e3f2d03569ce002993459c3dddbc09b3`. The copied DMG passed code-signature,
stapler-ticket, disk-image, Gatekeeper, and checksum verification.
The 0.5.1/build 10 native compatibility update recognizes the Service `serviceBuild` response property added after
build 9. The older app's strict generated decoder rejects that unknown property after its health-only test succeeds.
Apple accepted and the release workflow stapled build 10 on August 5, 2026 under notarization submission
`baffb509-1e96-4d8e-a56e-59a630de1bfe`. Its SHA-256 checksum is
`51f8704b3a1769b51f29d7f3b611384e888cf02c43a135d488c9458b92965458`. The release artifact passed app and DMG
code-signature checks, stapler-ticket validation, disk-image verification, and Gatekeeper assessment.

### One-Time Developer ID Setup

The release Mac needs a valid `Developer ID Application` identity for Team `5GRR76N48V`. An `Apple Development`
identity is sufficient for Xcode development builds but cannot sign a direct-download release.

Preferred Xcode setup:

1. Open Xcode **Settings > Accounts**.
2. Select `dkluis@icloud.com`, then the `Dick Kluis` team.
3. Open **Manage Certificates**.
4. Use the add button to create a **Developer ID Application** certificate.
5. Confirm that it appears in Keychain Access under **My Certificates** with its private key.

If Xcode cannot create it, use the Apple Developer
[Developer ID certificate procedure](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/).
Create a certificate signing request in Keychain Access, choose **Developer ID Application** in the developer portal,
upload the request, download the certificate, and double-click it to install it in the login Keychain. A
`Developer ID Installer` certificate is not needed because TorrentCore uses a drag-to-Applications DMG rather than an
installer package.

Verify the result:

```bash
security find-identity -v -p codesigning
```

The output must contain a valid identity beginning with `Developer ID Application:` and ending with
`(5GRR76N48V)`. The private key remains in the Keychain on the release Mac. It is never embedded in or copied with the
app or DMG.

### One-Time Notarization Setup

Create an app-specific password for `dkluis@icloud.com` under **Sign-In and Security > App-Specific Passwords** at
[account.apple.com](https://account.apple.com/). Then run this command interactively:

```bash
xcrun notarytool store-credentials "TorrentCore-notary" \
  --apple-id "dkluis@icloud.com" \
  --team-id "5GRR76N48V"
```

Enter the app-specific password only at the secure prompt. Do not place it in the command, a script, an environment
file, or the repository. The command validates the credentials and saves them under the local Keychain profile
`TorrentCore-notary`. Do not add `--sync`; release credentials should remain local to the release Mac.

The profile is used only by `notarytool`. It is not embedded in the app, copied into the DMG, deployed to another Mac,
or available to TorrentCore Service/WebUI2.

Validate both one-time prerequisites without building:

```bash
./Scripts/release-macos-app.zsh --check
```

### Construct A Release

Before constructing a release, confirm the working tree contains the intended commit and run the relevant native tests
from [testing.md](testing.md). The standalone script still has historical defaults; pass the approved Native identity
explicitly:

```bash
./Scripts/release-macos-app.zsh --version 1.12.2 --build 31
```

The script:

1. validates the Developer ID identity and local notary Keychain profile
2. creates a Release archive with automatic signing
3. exports and verifies the Developer ID-signed `TorrentCore.app`
4. verifies the requested version and build and an Arm64-only executable
5. creates a compressed DMG containing `TorrentCore.app` and an `Applications` shortcut
6. signs the DMG, submits it with `notarytool --wait`, and staples the accepted ticket
7. verifies the ticket, disk image, and Gatekeeper assessment
8. copies the verified artifact to the configured deployment directory and prints its SHA-256 checksum

Intermediate archive, export, and disk-image staging files use a dedicated `/private/tmp/TorrentCore-release.*`
directory and are removed when the script exits. The script refuses to replace an existing same-version DMG. Use
`--overwrite` only when replacing that exact artifact is intentional.

For a later release, supply the new values explicitly:

```bash
./Scripts/release-macos-app.zsh --version 1.12.2 --build 31
```

The script accepts `--output-dir`, `--notary-profile`, and `--signing-identity` overrides. Run `--help` for the complete
command surface. A failed notarization produces no release in the deployment directory.

### Install, Upgrade, And Verify

On the destination Mac:

1. Open `TorrentCore-macOS-App-<version>.dmg`.
2. Drag `TorrentCore` onto the `Applications` shortcut.
3. Eject the disk image.
4. Launch TorrentCore from Applications.
5. Allow local-network access when macOS asks, then create or select the TorrentCore connection profile.

An upgrade uses the same steps and replaces `TorrentCore.app` in Applications. The stable bundle identifier preserves
device-local connection profiles, refresh preferences, and appearance settings. There is no automatic updater in this
release.

Optional command-line checks:

```bash
xcrun stapler validate "/path/to/TorrentCore-macOS-App-0.5.1.dmg"
spctl --assess --type open --context context:primary-signature --verbose=4 \
  "/path/to/TorrentCore-macOS-App-0.5.1.dmg"
```

### Uninstall And Recovery

To uninstall the app, quit TorrentCore and move `/Applications/TorrentCore.app` to the Trash. That leaves device-local
app settings available for a later reinstall.

For a complete client-only reset, also use Finder **Go > Go to Folder** to open
`~/Library/Containers/com.conadv.TorrentCore.mac` and move that exact container to the Trash. This removes native-client
profiles and preferences. Never remove `~/TorrentCore`, the TorrentCore database, logs, download directories, Service,
or WebUI2 as part of native-app uninstall or recovery.

If the native app is unavailable:

- use WebUI2 at `http://<torrentcore-host>:7510`
- inspect the Service API at `http://<torrentcore-host>:7033/swagger` inside the trusted LAN/VPN boundary
- reinstall the current or previous notarized DMG without changing the Service deployment

The Mac app contains no .NET runtime, Service executable, WebUI2 files, TorrentCore database, or downloaded torrent
data.
