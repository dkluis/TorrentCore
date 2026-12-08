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
| REL-001 | High | Operator validation | Dick Production (`CA-Desktop`) runs TorrentCore Service `1.0.0` build `17` from `8a5d8c8`, built 2026-11-18 (operator, from the Service's version information, 2026-12-03). That build contains every change since `5bc6252`: legacy WebUI retirement and `ILogger` removal (`556f3c3`), MonoTorrent adapter hardening and cleanup (`b935b3a`, `f23743b`), once-per-tick torrent reads with change-only persistence (`22cec98`), managed apps `1.0.0` build `17` (`6b7f52f`), `409` for an unrecoverable manual metadata reset (`17abb63`), callback dispatch logged as Information with rejected adds identified (`214f077`), and `TorrentCore.<date>.<installation>.<release-name>` release naming (`8a5d8c8`). Only documentation changed after `8a5d8c8`. Not yet known: what WebUI2 and Native run on Dick, and what Tom and Test run. | Operator confirms the WebUI2 and Native versions on Dick and what Tom and Test run; close this item for Dick, and plan any remaining installation through the normal assessment and DMG process. |
| REL-002 | High | Operator validation | The empty-manifest fix (`5bc6252`, 2026-10-28) keeps a torrent with an empty MonoTorrent file list pending instead of rejecting it as `MissingVideo`, and validates the cleanup plan before removal. It follows the VisionQuest S01E05 incident. Focused local tests passed. Installed on Dick Production: the Service there runs `8a5d8c8`, which contains it (REL-001, 2026-12-03). | Confirm the behavior when a real empty-manifest case occurs. |
| DEP-001 | Medium | Operator validation | Tom's target is `toms-mac-mini-1` (`8629fe1`, operator decision 2026-11-05). The VM is deprecated. No installation has been migrated. Same move as TVMaze DEP-011. | During the operator-controlled move, preserve the database and runtime state, download paths, `torrentcore.env`, and WebUI2 connection profiles, and reconcile callbacks and endpoints. See [Deployment](./deployment.md#combined-servicewebui2-and-native-ui-dmg). |
| DEP-002 | Medium | Documentation | The published installed-state snapshots are out of date: Dick `CA-Desktop` shows `torrentcore.2026.08.20.Dick.PayloadStaleRotation-Patch` (`0.8.0` build `15`); Test `CA-Server` shows `torrentcore.2026.08.05.Dick.ConnectionLeakHotfix` (`0.5.1`, older snapshot format); Tom has none. They cannot establish what is installed. The Dick Service itself reports `1.0.0` build `17` (`8a5d8c8`) on 2026-12-03 (REL-001). | Operator refreshes the snapshots, or decides whether TorrentCore verify should publish them as TVMaze does. |
| DEP-003 | Low | Operator validation | The ARM publish change that lets managed-app dependencies restore (`47e4b45`) has only been checked statically. | Confirm with the next real ARM package build. |
| DEP-004 | Low | Deferred | On macOS 27, `hdiutil create` prints a deprecation warning recommending `diskutil image create`. TorrentCore uses it in `Scripts/ServiceAppDMG/build-package-dmg.zsh` and `Scripts/release-macos-app.zsh`. Builds still succeed. Related to TVMaze DEP-015. | Migrate in one bounded packaging change, then prove signing, notarization, stapling, and Gatekeeper with the next real DMG. Do it sooner if Apple removes the command. |

## Validation Gaps

| ID | Priority | Status | Work | Next action |
| --- | --- | --- | --- | --- |
| VAL-001 | Medium | Operator validation | Slice 6 History rejection evidence (`1f28712`): rendering, filtering, selection, copy, and Downloads exports in Native and WebUI2 still need live acceptance. Pairs with TVMaze ACQ-011. See [Testing](./testing.md#slice-6-history-evidence-verification-2026-10-25). | Validate against retained CA-Server rejection records after the release is installed. |
| VAL-002 | Medium | Operator validation | Payload rejection: restart-applied validation settings and a live `MissingVideo` rejection have not been demonstrated. CA-Server evidence covers executable, `.7z`, and `.iso` rejection with alternate handling. | Record the next real case; no forced test is planned. |
| VAL-003 | Low | Deferred | VPN recovery: ExpressVPN application launch, attempt exhaustion, and cancellation lack live evidence; PIA live Service-context command access and outage recovery need acceptance; off-site routed-VPN verification is environmentally deferred. | Record evidence when these cases occur naturally. |
| VAL-004 | Low | Needs discussion | Native macOS: saved-connection startup on macOS 27 (`0.3.1` build `5`) and separate-Mac install-over acceptance for `0.3.1` and `0.4.1` were left pending. Later Native releases (now `1.1.0` build `18`) may have settled them. | Operator confirms whether these are already resolved; close or retest accordingly. |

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
| UI-001 | Medium | In progress | Gap analysis and overhaul of TorrentCore Native against the [Native UI Baseline](https://github.com/dkluis/TVMaze/blob/master/docs/native-ui-baseline.md), accepted 2026-12-03 (TVMaze UI-009). Includes the colour scheme, the date and time rule, and the Dashboard concepts, so TorrentCore's Dashboard uses the same concepts as TVMaze's. WebUI2 changes only when an API change needs it; its other alignment is a later gap analysis. Decisions, inventory, findings, and slices: [UI Baseline Alignment](./decisions/ui-baseline-alignment.md). | Slice 1 (start-up and priority, D-10) is deployed on Test and Dick (Shared DMG `TorrentCore.2026.12.04.shared.startup-and-priority`, Service `1.1.0` build `18`). P2 walkthrough done 2026-12-04; P3 dispositions done 2026-12-05 (P4 slices 2–11 planned). P4 slices 2 (Colours), 3 (Text size), 4 (Values), and 5 (Shared table pieces) verified 2026-12-05/06 (Native `1.2.0` build `19` to `1.5.0` build `22`, run from Xcode). Slice 6 (Filters and date ranges) verified 2026-12-06 against Test and deployed to Dick Production with Shared DMG `TorrentCore.2026.12.06.shared.filters-and-date-ranges` (Service `1.2.0` build `19`, WebUI2 `1.0.0` build `19`, Native `1.6.0` build `23`). Slice 7 (Service data fixes) built 2026-12-06 (Service `1.3.0` build `20`, Native `1.7.0` build `24`); committed `572c131`, deployed to Test (`api/host/status`: Service `1.3.0`, build `572c131`), and verified 2026-12-06 against Test, and deployed to Dick Production with Shared DMG `TorrentCore.2026.12.06.shared.service-data-fixes` (Service `1.3.0` build `20`, WebUI2 `1.0.0` build `20`, Native `1.7.0` build `24`). Slice 8 (Service lists, reasons, and wording) scope agreed and built 2026-12-06 (Service `1.4.0` build `21`, Native `1.8.0` build `25`), committed `d11ddf6`, follow-ups (Remove during a reset, refusal sentences, duplicate reply, lists as part of connecting) committed `9d1446f`, copied to Test 2026-12-06 (Service `1.4.0+9d1446f…`), and verified 2026-12-06 against Test, and deployed to Dick Production with Shared DMG `TorrentCore.2026.12.06.shared.lists-reasons-and-wording-2` (Service `1.4.0` build `21`, WebUI2 `1.0.0` build `21`, Native `1.8.0` build `25`; the first DMG failed at Apply, fixed in `6124c3e`). Operator deletes the `.TorrentCore*.app.20261206-*_apply.previous` apps left by the failed attempts. Slice 9 (Overlays) agreed, built, and verified 2026-12-07 from Xcode against Production (Native `1.9.0` build `26`; hover-note console lines left for now). Slice 10 (Settings, Connection, Add Magnet, messages) agreed and built 2026-12-07 (Native `1.10.0` build `27`). Slice 10 committed `171bc87`. Slice 11 (Dashboard) agreed and built 2026-12-07 (Service `1.5.0` build `22`, Native `1.11.0` build `28`). Slice 11 committed `51b086f`, copied to Test (Service `1.5.0+51b086f…`), and verified 2026-12-07 from Xcode against Test; Native `1.11.0` reads host status only from Service `1.5.0`. Slice 11 follow-ups (File Wait card title, no Environment row) and slice 12 (Slow Operations graph on the Dashboard) built 2026-12-07 (Native `1.12.0` build `29`) and verified 2026-12-07 from Xcode against Test. Slice 12 committed `b3de350` and `main` fast-forwarded to it. Shared DMG `TorrentCore.2026.12.07.shared.settings-and-dashboard` installed on Dick Production 2026-12-07 (Service `1.5.0` build `22`, WebUI2 `1.0.0` build `22`, Native `1.12.0` build `29`). Bug fix Native `1.12.1` build `30` (Slow Operations filters saved, with Clear Filters and Reset Filters) verified 2026-12-07 from Xcode, committed `6dad498`, and pushed. Shared DMG `TorrentCore.2026.12.07.shared.nativeui-deploy-optimization-refactorings` (Service `1.5.0` build `22`, WebUI2 `1.0.0` build `22`, Native `1.12.1` build `30`) installed on Dick Production 2026-12-07, all working. Bug fix Native `1.12.2` build `31` (Torrents Progress kept its `%` at `100.0%`) verified 2026-12-08 from Xcode, committed `65d4ef0`, and pushed. Shared DMG `TorrentCore.2026.12.08.shared.native-progress-percent-fix` (Service `1.5.0` build `22`, WebUI2 `1.0.0` build `22`, Native `1.12.2` build `31`) built from `65d4ef0` and installed on Dick Production 2026-12-08. Next: install this DMG on Tom (`toms-mac-mini-1`) on 2026-12-08, in place of the 2026-12-07 DMG. |
| UI-002 | Medium | Ready | WebUI2 keeps saved connections per browser: the browser's site storage holds an identity, and the host keeps that identity's connections in `~/TorrentCore/WebUI2/Config/browser-connections/` (see [Architecture](./architecture.md)). A browser that loses its site data starts with no connection; on Dick Production on 2026-12-06 WebUI2 opened in Safari without one after the slice 8 install. Operator decision (2026-12-06): one list of connections per WebUI2 host, shared by every browser that uses it; Native and WebUI2 keep separate connections, with no export or import. | Agree the details (what happens to existing per-browser files, whether the active connection is shared too), then build, update [Architecture](./architecture.md) and [Development](./development.md), and deploy with the next DMG. |

## Completed Recently

| Date | Item | Result |
| --- | --- | --- |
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
