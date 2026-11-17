# Deployment Release History

Historical release records moved from [deployment.md](../deployment.md) when the legacy WebUI was retired
(2026-11-17). These describe past three-app (Service/WebUI/WebUI2) packages and are not current requirements.

## Intel Deployment DMGs

The Dick `torrentcore.2026.08.05.Dick.MetadataAdmissionRecovery` Intel deployment DMG was accepted and stapled on
August 5, 2026 under notarization submission `b4404683-2c07-4939-abe7-63c627ac886f`. Its SHA-256 checksum is
`a8c8b6be577efa5ab3c2dbc3f0972cc97686f77b7638206121d2463a6704e5f1`. The final copied artifact passed code-signature,
stapler-ticket, disk-image, Gatekeeper, full internal-checksum, distinct-main-UUID, and helper-entitlement verification.

The 0.5.1 Dick `torrentcore.2026.08.05.Dick.ConnectionLeakHotfix` Intel deployment DMG was accepted and stapled on
August 5, 2026 under notarization submission `ca9d691f-dcf4-40ff-b573-2577f35ace86`. Its SHA-256 checksum is
`cf4d0d59a9e9a48b7234cd3213942837b2dae49f8694f7a25f42c45d45fe0502`. The final copied artifact passed the same
signature, stapler-ticket, disk-image, Gatekeeper, internal-checksum, distinct-main-UUID, and entitlement verification.

## Arm64 Combined DMGs

The Dick `torrentcore.2026.08.13.Dick.WebUIAlignment` Arm64 release was staged permanently under
`Deployments/TorrentCore-Deployments/Dick`, reviewed and approved by the operator, and then built from clean commit
`b43f55545f2e9367af7295ad0700466d13405774`. Apple accepted notarization submission
`8bd817c5-861a-4c14-9dbc-58304c026461`. The final stapled DMG SHA-256 is
`7d0e3844988ee1d74dde0e1ce9db7d4d4c668460dc1bd405db191242b756b746`; its signature, stapler ticket, disk-image
checksum, Gatekeeper assessment, mounted file checksums, required root helpers, all three app signatures, and
machine-local connection-file exclusion passed outside-sandbox verification.

The Dick `torrentcore.2026.08.19.Dick.QueueControls-Patch` Arm64 release was staged permanently under
`Deployments/TorrentCore-Deployments/Dick` from queue-controls source commit
`596ce3e5f94785dcaff0428676c2d5a19482b1ee`. Apple accepted notarization submission
`dd5a4890-41a3-4040-8426-4fad3de263d6`. The final stapled DMG SHA-256 is
`4e788c2e9fe6b7e39a875f1036fc3fb9fce8e6cd6b62ca15d9dcbfc9854ed0d9`; mounted layout, package checksums, all app
signatures, Gatekeeper assessment, and the stapler ticket passed outside-sandbox verification. Deployment and copied
production-database validation on August 20 confirmed version `0.8.0`/build `14`, schema migration 21, durable queue
intent, protected priority-attempt rotation and expiry, hold behavior, and enforcement of the combined active-work
ceiling without download preemption.

The Dick `torrentcore.2026.08.20.Dick.PayloadStaleRotation-Patch` Arm64 release was staged permanently under
`Deployments/TorrentCore-Deployments/Dick` from clean payload-rotation source commit
`97d660f9fda486f76bc83fd709583d520ffcfad7`. Apple accepted notarization submission
`5c1bc95d-a675-4f7e-a8b5-cbb853636e6a`. The final stapled DMG SHA-256 is
`afa1ea93a07d9845c0eb9830b27cdbfdf1253784ec0d7566b72360b8fc3c651f`; version `0.8.0`/build `15`, schema migration
22, protected machine-local WebUI connection-file exclusion, all app and DMG signatures, Gatekeeper assessment,
stapler ticket, and disk-image checksum passed release and independent outside-sandbox verification. This release is
the deployed payload-stale download rotation cutover, including durable operator diagnostics and settings plus Last
Updated history filtering. Two copied production-database audits completed Slice 6 on August 20: 21 downloads yielded
at the configured 45-minute boundary with no rotation failures, six automatic retries later re-entered active work,
nine downloads completed, metadata and protected-priority rotation continued, the combined ceiling remained enforced,
and final operator cleanup retained history with zero live torrents.

## Media Payload Slice 6 Source Scope (2026-10-25)

The changed runtime components are Service, Native macOS 1.1.0 build 18, and WebUI2. Legacy WebUI has no Slice 6 UI
changes; it is not retired by this release. The managed packaging identity remains 0.8.0 build 15 and the HTTP API
remains v1. Updated clients opt in to History evidence; old clients retain their previous response shape. No SQLite
migration or retention change is required. This records source scope only; packaging, installation, and CA-Server UI
acceptance have not been established. Keep the standard packaging/install workflow and host-local settings preservation.
See [operator settings](operator-settings.md#inspecting-media-payload-rejections-slice-6) and
[verification](testing.md#slice-6-history-evidence-verification-2026-10-25).
