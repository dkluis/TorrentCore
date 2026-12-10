# TorrentCore Work Queue

## Purpose

This is the central list of unfinished, deferred, optional, and documentation-maintenance work for TorrentCore. Use it
as the starting point when choosing the next task. Detailed designs stay in their linked documents; an item in an
archived plan is not active unless it appears here.

Update this file when a new issue must be remembered, an operator decision changes scope or priority, or
implementation, validation, packaging, or rollout changes an item's status. Move finished items to Completed Recently
with a short result instead of deleting them.

Created 2026-11-19 from the active docs, Git history, the published installed-state snapshots, and operator decisions
recorded in earlier sessions. Items shared with TVMaze name the matching TVMaze queue ID.

## Status And Priority

Statuses: `Ready`, `Needs discussion`, `In progress`, `Operator validation`, `Watch` (no action unless the condition
recurs), `Deferred`, `On hold`, `Documentation`.

Priorities: `High` (correctness, recovery, operator safety, or undeployed fixes), `Medium` (functional, deployment, or
maintainability work without an immediate blocker), `Low` (optional capability, cleanup, or hardening).

## Release And Deployment

| ID | Priority | Status | Work | Next action |
| --- | --- | --- | --- | --- |
| REL-001 | High | Operator validation | Roll out the changes since `5bc6252`: legacy WebUI retirement and `ILogger` removal (`556f3c3`), MonoTorrent adapter hardening and cleanup (`b935b3a`, `f23743b`), once-per-tick torrent reads with change-only persistence (`22cec98`), `409` for an unrecoverable manual metadata reset (`17abb63`), callback dispatch logged as Information with rejected adds identified (`214f077`), and release naming (`8a5d8c8`). Dick Production has them: since 2026-12-08 it runs Shared DMG `TorrentCore.2026.12.08.shared.native-progress-percent-fix` (`65d4ef0`; Service `1.5.0` build `22`, WebUI2 `1.0.0` build `22`, Native `1.12.2` build `31`). Test runs Service `1.5.0` (`51b086f`, copied 2026-12-07); its WebUI2 is not recorded, and Native is run from Xcode. | Record Test's WebUI2 version, then close this item. |
| REL-002 | High | Operator validation | The empty-manifest fix (`5bc6252`, 2026-10-28) keeps a torrent with an empty MonoTorrent file list pending instead of rejecting it as `MissingVideo`, and validates the cleanup plan before removal. It follows the VisionQuest S01E05 incident. Focused local tests passed. Installed on Dick Production since 2026-12-03 (Service `8a5d8c8`, now `65d4ef0`; REL-001). | Confirm the behavior when a real empty-manifest case occurs. |
| DEP-002 | Medium | Documentation | The published installed-state snapshots are out of date: Dick `CA-Desktop` shows `torrentcore.2026.08.20.Dick.PayloadStaleRotation-Patch` (`0.8.0` build `15`); Test `CA-Server` shows `torrentcore.2026.08.05.Dick.ConnectionLeakHotfix` (`0.5.1`, older snapshot format). They cannot establish what is installed. Still unchanged on 2026-12-08, although Dick now runs Service `1.5.0` build `22` (REL-001). Deployment state now lives under `~/TorrentCore/.deploy`. | Operator refreshes the snapshots, or decides whether TorrentCore verify should publish them as TVMaze does. |
| DEP-004 | Low | Deferred | On macOS 27, `hdiutil create` prints a deprecation warning recommending `diskutil image create`. TorrentCore uses it in `Scripts/ServiceAppDMG/build-package-dmg.zsh` and `Scripts/release-macos-app.zsh`. Builds still succeed. Related to TVMaze DEP-015. | Migrate in one bounded packaging change, then prove signing, notarization, stapling, and Gatekeeper with the next real DMG. Do it sooner if Apple removes the command. |

## Validation Gaps

| ID | Priority | Status | Work | Next action |
| --- | --- | --- | --- | --- |
| VAL-001 | Medium | Operator validation | Slice 6 History rejection evidence (`1f28712`): rendering, filtering, selection, copy, and Downloads exports in Native and WebUI2 still need live acceptance. The History screens have since changed under UI-001 (slices 4–6). Pairs with TVMaze ACQ-011. See [Testing](./testing.md#slice-6-history-evidence-verification-2026-10-25). | Validate against retained CA-Server rejection records after the release is installed. |
| VAL-002 | Medium | Operator validation | Payload rejection: restart-applied validation settings and a live `MissingVideo` rejection have not been demonstrated. CA-Server evidence covers executable, `.7z`, and `.iso` rejection with alternate handling. | Record the next real case; no forced test is planned. |
| VAL-003 | Low | Deferred | VPN recovery: ExpressVPN application launch, attempt exhaustion, and cancellation lack live evidence; PIA live Service-context command access and outage recovery need acceptance; off-site routed-VPN verification is environmentally deferred. | Record evidence when these cases occur naturally. |
| VAL-004 | Low | Needs discussion | Native macOS: saved-connection startup on macOS 27 (`0.3.1` build `5`) and separate-Mac install-over acceptance for `0.3.1` and `0.4.1` were left pending. Later Native releases (now `1.12.2` build `31`) may have settled them. | Operator confirms whether these are already resolved; close or retest accordingly. |

## Watch Items And Options

| ID | Priority | Status | Work | Next action |
| --- | --- | --- | --- | --- |
| OPS-001 | Medium | Watch | 2026-10-25 Production slowdown: 38 overlapping warnings from 12 slow ticks, maximum about 10.8 s. Time Machine, VPN activity, and a same-day deployment are correlations only. MonoTorrent stays at `3.0.2`. | Operator decision: change nothing (code, thresholds, settings, dependencies, services) unless it recurs. Compare against REL-001's persistence change if it does. |
| IMP-001 | Low | Deferred | Stagger the synchronous metadata restart work that can combine into a roughly four-second synchronization tick. Observed ticks stayed under the five-second threshold. See [Improvement Options](./improvement-options.md#synchronization-outliers). | Revisit only if ticks exceed the threshold. |
| IMP-002 | Low | Deferred | Diagnostic quality: manager count and synchronization-phase summaries in minute timing records, and queue-diagnostic state that verifies priority, hold, and automatic yield without relying on the UI. The callback-dispatch level part is done (`214f077`). See [Improvement Options](./improvement-options.md#diagnostic-quality). | Pick up when a diagnosis needs it. |
| WEB-001 | Low | On hold | A self-contained TorrentCore overview website for potential users is finished (general APIs and callbacks, no TVMaze). Private publication was blocked on 2026-11-07: no working publish route or hosted URL. The page is not in this repository. | Preserve the page; do not rebuild it. Resume when a publication route exists. |

## User Interface

| ID | Priority | Status | Work | Next action |
| --- | --- | --- | --- | --- |
| UI-001 | Medium | In progress | Gap analysis and overhaul of TorrentCore Native against the [Native UI Baseline](https://github.com/dkluis/TVMaze/blob/master/docs/native-ui-baseline.md), accepted 2026-12-03 (TVMaze UI-009), including the colour scheme, the date and time rule, and the Dashboard concepts. WebUI2 changes only when an API change needs it (D-08). P1 inventory, P2 walkthrough (TUI-007–TUI-044), and P3 dispositions are done (2026-12-04/05). P4 slices 1–12 are deployed on Dick Production, the last as Shared DMG `TorrentCore.2026.12.08.shared.native-progress-percent-fix` (Service `1.5.0` build `22`, WebUI2 `1.0.0` build `22`, Native `1.12.2` build `31`). Decisions, findings, slices, and the full progress log: [UI Baseline Alignment](./decisions/ui-baseline-alignment.md). | Next: P5 (a draft gap list for the operator, including baseline changes to take back to TVMaze) and P6 (acceptance and follow-ups). Operator housekeeping: delete the `.TorrentCore*.app.20261206-*_apply.previous` apps left by the failed slice 8 apply. |
| UI-002 | Medium | Deferred | WebUI2 keeps saved connections per browser: the browser's site storage holds an identity, and the host keeps that identity's connections in `~/TorrentCore/WebUI2/Config/browser-connections/` (see [Architecture](./architecture.md)). A browser that loses its site data starts with no connection; on Dick Production on 2026-12-06 WebUI2 opened in Safari without one after the slice 8 install. Operator decision (2026-12-06): one list of connections per WebUI2 host, shared by every browser that uses it; Native and WebUI2 keep separate connections, with no export or import. | Operator decision 2026-12-08: wait until UI-001 has been through P6. Then agree the details (what happens to existing per-browser files, whether the active connection is shared too), build, update [Architecture](./architecture.md) and [Development](./development.md), and deploy with the next DMG. |
| UI-003 | Medium | Deferred | WebUI2 gap analysis against the [Native UI Baseline](https://github.com/dkluis/TVMaze/blob/master/docs/native-ui-baseline.md), the planned UI-001 follow-up (D-08). TVMaze tracks its own WebUI-2 analysis as UI-015. | Start after UI-001 P6; agree the approach with the operator first. |
| UI-004 | Low | Needs discussion | Consider stacking messages in the Native message box, as TVMaze now does (TVMaze UI-016, Native `2.7.0`, 2026-12-09; see TVMaze's [baseline Operator Feedback](https://github.com/dkluis/TVMaze/blob/master/docs/native-ui-baseline.md#operator-feedback-and-wording)). TorrentCore B-25 (slice 10) shows one message at a time in the lower left, and a newer message replaces the shown one. TVMaze keeps the lower-left box but stacks a newer message above the ones still shown; each message keeps its own timer (green and orange close after 6 s, red stays until closed) and its own close button; there is no limit and no Dismiss All; sheets keep their own box. Note only: no TorrentCore change was agreed. | Discuss with the operator whether to follow TVMaze, for example in UI-001 P5 when baseline differences are listed. |

## Completed Recently

| Date | Item | Result |
| --- | --- | --- |
| 2026-12-08 | Tom deployment tracking | Operator decision: Tom's installation state is not tracked in the work queue; the deployment scripting determines what a Tom DMG needs. DEP-001 (the move to Tom's Mac mini) was removed. |
| 2026-12-08 | DEP-003 ARM publish restore | Package evidence: Shared Arm DMGs built and installed on Dick Production from 2026-12-04 to 2026-12-08 use the Service app build script that `47e4b45` changed. The legacy WebUI script it also changed is retired. |
| 2026-12-04 | Separate component versions | Service, WebUI2, and Native each have their own version and build (`ce92450`); see [Deployment](./deployment.md). |
| 2026-12-04 | Service start-up and priority | Service and WebUI2 run as `ProcessType` `Standard`, start once, and apply/verify check the port owner (UI-001 slice 1, as TVMaze slice 10d); deployed on Test and Dick. |
| 2026-11-18 | Callback dispatch logging | Successful dispatches log as Information; rejected adds are identified (`214f077`). |
| 2026-11-17 | Persistence scalability | A tick reads the torrents table once and writes only changed rows (`22cec98`). |
| 2026-11-17 | Legacy WebUI retirement | `TorrentCore.WebUI` retired and `ILogger` removed (`556f3c3`); see [Current Decisions](./decisions/current-decisions.md). |
| 2026-11-17 | Recovery tracker announce timeout | Operator decision: leave the timeout as is; no hard limit is added. |
| 2026-08-20 | Payload-stale download rotation | Implemented and validated; see [Improvement Options](./improvement-options.md#payload-stale-download-rotation-implemented-and-validated). |
| 2026-08-19 | Queue diagnostics, Make Next, and Hold | Implemented; see [Improvement Options](./improvement-options.md). |

## Queue Maintenance Rules

- Keep item IDs stable so discussions and commits can refer to them.
- Keep detailed design in a focused document and link it here.
- Record operator decisions as they are made; do not silently resolve `Needs discussion` items.
- Keep implementation, validation, packaging, and rollout separate; completing one does not imply the next.
