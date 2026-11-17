# TorrentCore Scripts

This folder contains:

- repo-side deploy scripts
- host-side launch-agent management scripts
- shared launch-agent templates and environment example files
- `ServiceApp/`: the Arm64 background-app launcher, packager, signer, and verifier
- `WebUI2App/`: the Arm64 WebUI2 background-app launcher, packager, signer, and static-content verifier
- `MacOSApp/`: the signed native macOS UI app archive/export helper
- `ServiceAppDMG/`: the persistent TorrentCore release-package staging, combined Service/WebUI2/native-UI DMG
  construction, and managed-app deployment tools

For the current runtime and deployment model, use [docs/deployment.md](../docs/deployment.md).

Important rule:

- deploy scripts run from a repo machine
- runtime control scripts run on the actual TorrentCore host
- `--restart` is only valid when the deploy command runs on the same host as the runtime
- managed-app DMGs always deploy Service and WebUI2 together, retire any installed legacy WebUI LaunchAgent and
  app, install the native UI only through a manual drag to `/Applications`, and retain the legacy scripts as inactive
  recovery material
- the legacy Blazor WebUI is retired; `install-launch-agents.zsh all` removes a remaining `com.torrentcore.webui`
  LaunchAgent
