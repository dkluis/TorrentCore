# UI Baseline Alignment (UI-001)

## Purpose And Status

Review TorrentCore Native against the
[Native UI Baseline](https://github.com/dkluis/TVMaze/blob/master/docs/native-ui-baseline.md) (accepted 2026-12-03,
TVMaze D-35), then fix the gaps in small slices. WebUI2 changes only when an API change needs it (D-08). The
process follows TVMaze UI-009 ([progress](https://github.com/dkluis/TVMaze/blob/master/docs/decisions/native-ui-baseline-progress.md),
[inventory](https://github.com/dkluis/TVMaze/blob/master/docs/decisions/native-ui-baseline-inventory.md),
[findings](https://github.com/dkluis/TVMaze/blob/master/docs/decisions/native-ui-baseline-findings.md)). Work-queue
item: [UI-001](../work-queue.md#user-interface).

Status: **P1 done** (Native, source only; operator review done 2026-12-04). P2 waits for the deployment discussion. Branch
`ui/baseline-alignment` from `main` at `cf62fcd`; first commit `1f15e58`; not pushed or merged.

## Scope

- In scope: TorrentCore Native (`clients/apple/Apps/TorrentCoreMac` and `clients/apple/Packages/TorrentCoreKit`).
  Out of scope: `TorrentCoreMobile`.
- WebUI2 (`src/TorrentCore.WebUI2/Client`) changes only when a UI-001 API change needs it; its other alignment with
  the baseline is later work (D-08).
- The baseline lives in the TVMaze repository; this repository keeps no copy. TorrentCore-specific notes only here.
  Rule changes go back to the TVMaze baseline after the operator agrees.
- The Dashboard uses the baseline's Dashboard concepts; the contents are TorrentCore's own.
- Walkthrough screenshots come from Production (CA-Desktop), looking only. If something must change to see a
  behaviour, it is put back.

## Agreed Decisions

TVMaze decisions are cited as "TVMaze D-##" so the two number sets do not mix.

| ID | Date | Decision |
| --- | --- | --- |
| D-01 | 2026-12-04 | The work is recorded in this one document (decisions, inventory, findings with dispositions, slice log), linked from UI-001. |
| D-02 | 2026-12-04 | Native first. Each fix then brings WebUI2 in line, in the same slice or right after. WebUI2 follows Native functionality and the TVMaze WebUI-2 table and overlay patterns. Replaced by D-08. |
| D-03 | 2026-12-04 | `TorrentCoreMobile` is out of scope. |
| D-04 | 2026-12-04 | The Dashboard uses the same concepts as the TVMaze Dashboard (baseline, Dashboard section). |
| D-05 | 2026-12-04 | Walkthrough screenshots come from Production, looking only; anything changed to see a behaviour is put back. |
| D-06 | 2026-12-04 | Phases P1–P6 as in TVMaze UI-009. P4 slices are built, deployed, and verified in Production one at a time. |
| D-07 | 2026-12-04 | Operator approved this document's outline. Numbering: decisions `D-##`, candidates `R-##` (reuse), `A-##` (API boundary), `B-##` (operator behaviour), findings `TUI-###`. |
| D-08 | 2026-12-04 | WebUI2 is updated only when a UI-001 API change needs it, so it keeps working with the API. All other WebUI2 alignment with the baseline is done later, as a separate gap analysis. This is how TVMaze handled WebUI-2: it was kept up to date with every TVMaze API change during UI-009, and the rest of its alignment is TVMaze UI-015 (operator). Replaces D-02. |
| D-09 | 2026-12-04 | The deployment changes (LaunchAgent `ProcessType`, starting each service once, and Intel Test packaging) are done inside UI-001, as TVMaze did slice 10d inside UI-009. The details are open questions Q-01–Q-07. |
| D-10 | 2026-12-04 | Slice 1 scope agreed (from Q-01–Q-07): `ProcessType` `Standard` for Service and WebUI2 in all four LaunchAgent templates, no `LowPriorityIO`; plain `kickstart` after `bootstrap` in every install path, `restart` keeps `kickstart -k` only for a loaded job; both launchers hold early stop signals; DMG apply and verify, and `install-launch-agents.zsh` on Test, fail naming the process when port 7033 or 7510 is held outside launchd. Version and build, rollout order, and package type are decided before packaging. |

## Phases

| Phase | Activity | Output | Status |
| --- | --- | --- | --- |
| P1 | Inventory Native from source, screen by screen, against the baseline | [P1 Inventory](#p1-inventory) | Done (2026-12-04): operator review done |
| P2 | Walkthrough using the operator's Production screenshots | [P2 Walkthrough](#p2-walkthrough) | Not started |
| P3 | Findings, each with a disposition the operator agrees one at a time | [P3 Findings](#p3-findings) | Not started |
| P4 | Small fix slices, each built, deployed, and verified in Production before the next | [P4 Fix Slices](#p4-fix-slices) | Not started |
| P5 | TorrentCore notes and gap list | [P5 Notes And Gap List](#p5-notes-and-gap-list) | Not started |
| P6 | Operator acceptance and work-queue follow-ups | [P6 Acceptance](#p6-acceptance-and-follow-ups) | Not started |

Working rules are in [AGENTS.md](../../AGENTS.md), [deployment](../deployment.md), and [testing](../testing.md).

## P1 Inventory

**Evidence level: source only** (branch `ui/baseline-alignment` at `cf62fcd`). Numbered items are candidates, not
findings; P3 decides them with the operator. Paths below are relative to `clients/apple/Apps/TorrentCoreMac` unless
they start with `Packages/`.

### Native: App Structure

| Part | Location | Role | Size |
| --- | --- | --- | --- |
| App target | `clients/apple/Apps/TorrentCoreMac` | SwiftUI shell, views, table helpers | 13 files, about 10,450 lines |
| `TorrentCoreAPI` | `Packages/TorrentCoreKit/Sources/TorrentCoreAPI` | Client facade over the service HTTP contract, models | 8 files |
| `TorrentCoreFeatures` | `Packages/TorrentCoreKit/Sources/TorrentCoreFeatures` | `TorrentCoreFeatureSession` (connection, refresh, actions), presentation, help catalog, profiles | 10 files |
| Version | Xcode project | Native `1.1.0` (18) | |

One window: navigation sidebar (fixed 220 pt), toolbar, content, and a connection status bar. Minimum size
1,000 × 650, default 1,580 × 760. An environment bar (Production blue, Test red) sits under the title bar. Every
read and action goes through `TorrentCoreFeatureSession` to the TorrentCore service API.

### Native: Screens

| Destination | Sections, overlays, sheets | Source | Session resources and actions |
| --- | --- | --- | --- |
| Dashboard | Groups: Service, VPN Connection, Current Transfer, Torrent States, Capacity & Startup Recovery, Recent Lifecycle Events | `TorrentCoreMacDashboardView.swift` | host status, dashboard lifecycle |
| Torrents | Torrent overlay; Peers and Trackers sheets; Add Magnet sheet (toolbar) | `TorrentCoreMacTorrentsView.swift`, `TorrentCoreMacTorrentDiagnosticsView.swift` | torrents, torrent detail, peers, trackers, categories · `addMagnet`, `pause`, `resume`, `makeNext`, `hold`, `releaseHold`, `resumeNext`, `resumeOnHold`, `refreshMetadata`, `resetMetadataSession`, `retryCompletionCallback`, `remove` |
| History | History overlay; abandoned-records bar | `TorrentCoreMacHistoryView.swift` | history, history detail, abandoned history, `refreshHistoryFilterOptions` |
| Logs | Log overlay | `TorrentCoreMacLogsView.swift` | logs, `refreshActivityLogFilterOptions` · `deleteOrphanedLogs` |
| Service Settings | Groups: Downloads, Seeding & Cleanup, Metadata Recovery, Engine, VPN Egress, Diagnostics, Completion Callback, Categories, Cleanup | `TorrentCoreMacServiceSettingsView.swift` | runtime settings, categories · `updateRuntimeSettings`, `updateCategory`, `restartService`, `cleanupLogs`, `cleanupHistory`, `deleteOrphanedLogs` |
| Connection | Profile list and editor | `TorrentCoreMacConnectionView.swift` | `testConnection` · profile add/update/remove/select (local and Keychain) |
| App Settings (⌘,) | Appearance, Refresh, Connections | `TorrentCoreMacSettingsView.swift` | local preferences only |

### Native: Components Against The Baseline

| Baseline component (TVMaze name) | TorrentCore Native today |
| --- | --- |
| `TVMazeMacTheme` | None; system accent plus literal colours |
| `tvMazeFont`, `TVMazeMacText` | None; no Text Size setting |
| `TVMazeMacTableColumnSizing` | None |
| `pageSizes`, `TVMazeMacPaginationBar` | `TorrentCoreMacTableSupport.pageSizes`, `TorrentCoreMacPaginationBar`; also `TorrentCoreTorrentPageSize` in the Kit |
| `TVMazeMacEmptyResults` | None; per-view `ContentUnavailableView` |
| `TVMazeMacFilterButtons` | None; per-view buttons |
| `TVMazeMacDateTimeFilter` | None; per-view checkbox plus `DatePicker` |
| `TVMazeMacDisplayFormatter`, `TVMazeMacDurationFormatter` | `TorrentCoreDisplayFormatter` (Kit); no duration formatter |
| `TVMazeMacTableExport` | `TorrentCoreMacTableExport` |
| `TVMazeMacCheckbox` | None |
| `TVMazeMacOverlayTitle`, `TVMazeMacRelatedData`, `TVMazeMacOverlayActions` | None; each overlay builds its own |
| `TVMazeMacCopyableValue` | `TorrentCoreMacCopyableDetailRow` |
| `tvMazeHelp` | None; `TorrentCoreMacHelpButton` (popover) and `.help` |
| `tvMazeToast` | `torrentCoreToast` |
| `TVMazeMacSectionSplit`, `TVMazeMacStackedSplit` | None |
| `allowedValues` | None |
| (no TVMaze equivalent) | `torrentCoreTrailingOverlay` (resizable overlay), `TorrentCoreMacPhaseBanner`, `TorrentCoreMacSortEditor`, `TorrentCoreMacProcessingPausedOverlay` |

### Native: Candidates

Operator behaviour (`B-##`):

| ID | Baseline section | Candidate | Source | Related |
| --- | --- | --- | --- | --- |
| B-01 | Colours | No colour definition and no accent colour asset, so the accent is the Mac's own accent; filter bars force `.tint(.orange)`; about 30 literal colours in views. Table style is not set, so tables probably keep row stripes (P2 to confirm). | `TorrentCoreMacTorrentsView.swift:716`, `TorrentCoreMacHistoryView.swift:613`, `TorrentCoreMacLogsView.swift:472` | S23 |
| B-02 | Text Size | No Text Size setting or View menu commands; two fixed font sizes. | `TorrentCoreMacComponents.swift:91`, `TorrentCoreMacHelp.swift:14` | |
| B-03 | Controls | Yes/no settings in grouped Forms show as switches: every Service Settings yes/no field (one also sets `.switch` explicitly) and App Settings Auto Refresh. Category rows already use checkboxes. | `TorrentCoreMacServiceSettingsView.swift:442`, `:515`, `:582`, `:622`–`:626`, `:664`, `:681`; `TorrentCoreMacSettingsView.swift:60` | S11 |
| B-04 | Controls | Make Next, Hold, Release Hold, Resume Next, and Resume on Hold are hidden when not available instead of greyed with a reason. Other overlay and toolbar actions are greyed without a reason; Add Magnet's hover note does not say why it is unavailable. | `TorrentCoreMacTorrentsView.swift:1783`–`1799`; `TorrentCoreMacContentView.swift:428`–`437` | |
| B-05 | Tables | Rows are 25, 50, 100, 250; the baseline is 25, 50, 100, 250, 1000, 5000. Defined twice. | `TorrentCoreMacTableSupport.swift:6`; `Packages/.../TorrentCorePresentation.swift` (`TorrentCoreTorrentPageSize`) | S1, R-01 |
| B-06 | Tables | Empty results have only the "No … Match" form; Torrents also has "No Torrents". The two-form message is not used. | `TorrentCoreMacTorrentsView.swift:1059`–`1080`, `TorrentCoreMacHistoryView.swift:415`, `TorrentCoreMacLogsView.swift:244` | |
| B-07 | Tables | Refresh: the toolbar Refresh (⌘R) exists, but it does not turn into a spinner and the status bar shows no last-refreshed time. Views have their own Refresh buttons (Dashboard empty state, Torrents unavailable state, Processing Paused, Peers, Trackers). An auto-refresh interval menu sits in the toolbar. | `TorrentCoreMacContentView.swift:414`–`426`, `:528`–`572`; `TorrentCoreMacDashboardView.swift:436`; `TorrentCoreMacTorrentsView.swift:1093`; `TorrentCoreMacComponents.swift:108`; `TorrentCoreMacTorrentDiagnosticsView.swift:332`, `:700` | S8 |
| B-08 | Tables | Table state: Torrents saves its State, Category, and Reason filters but not its search text; History and Logs filters live in shell memory only, so they are lost on restart; the Service Settings group resets to Downloads when the view is left. Page size, sort, columns, and overlay width are saved. Selection is kept by the shell. | `TorrentCoreMacTorrentsView.swift:319`–`343`, `TorrentCoreMacContentView.swift:122`–`127`, `TorrentCoreMacServiceSettingsView.swift:113` | |
| B-09 | Tables | Filter bars: Torrents filters as the operator types and has only Reset Filters; History has Search, Clear Filters, and Reset Filters in the middle of the first of three rows; Logs puts a destructive Delete Orphaned in the filter bar. Picker labels sit beside the field; text fields show their label only as hint text. | `TorrentCoreMacTorrentsView.swift:631`–`717`, `TorrentCoreMacHistoryView.swift:500`–`614`, `TorrentCoreMacLogsView.swift:459`–`466` | S4, S13, S15 |
| B-10 | Tables | Column minimum widths are 50–220 pt, and nothing stops SwiftUI from resizing columns on its own (TVMaze slice 15c). | `TorrentCoreMacTorrentsView.swift:760`–`800` | |
| B-11 | Tables | History loads up to 500 rows with no note when the list reaches that limit; Logs has the note. | `TorrentCoreMacHistoryView.swift:295`; `TorrentCoreMacLogsView.swift:219`–`230` | S2 |
| B-12 | Dates and Times | All timestamps go through one formatter that shows `M/d/yyyy h:mm AM` without seconds. | `Packages/.../TorrentCorePresentation.swift:178`–`193` | S10 |
| B-13 | Dates and Times | Filters: History uses date-only From/Through with checkboxes; Logs uses a checkbox plus the system `DatePicker`. Neither is one control per bound with the `00:00:00` / `23:59:59` defaults. | `TorrentCoreMacHistoryView.swift:565`–`585`, `TorrentCoreMacLogsView.swift:436`–`456` | S3, S14 |
| B-14 | Dates and Times | Peer durations use abbreviated units (`1h 5m`), not `HH:mm:ss`. Exports write UTC ISO timestamps, not local `yyyy-MM-dd HH:mm:ss`. | `TorrentCoreMacTorrentDiagnosticsView.swift:964`–`970`; `TorrentCoreMacTableSupport.swift:323`–`329` | |
| B-15 | Overlays and Fields | Overlay titles: Torrents has the name and a "State • Category" subtitle (baseline joins with " · "); History has the name and no subtitle; Logs uses the event type. | `TorrentCoreMacTorrentsView.swift:1736`–`1759`, `TorrentCoreMacHistoryView.swift:1057`–`1063`, Logs overlay | S17 |
| B-16 | Overlays and Fields | No "Related Data" group: Torrents shows Peers, Trackers, History, and Logs mid-overlay after Pause and Resume; History has "Show in Torrents" at the bottom; Logs has Show Torrent and Show History after the fields. Pause and Resume sit at the top instead of in an Actions group at the bottom. "Recovery Actions" and "Remove" are already at the bottom. | `TorrentCoreMacTorrentsView.swift:1771`–`1882`, `TorrentCoreMacHistoryView.swift:1166`–`1175` | S18, S19 |
| B-17 | Overlays and Fields | Info Hash has no Copy button (Torrent ID and Service Instance ID do). | `TorrentCoreMacTorrentsView.swift:2027`–`2030` | S20 |
| B-18 | Overlays and Fields | Hover notes inside overlays use `.help`, which TVMaze found does not show over a table (NUI-066). | `TorrentCoreMacTorrentsView.swift:1775`–`1881` | |
| B-19 | Overlays and Fields | Overlay fields use `LabeledContent` with right-aligned values. | `TorrentCoreMacComponents.swift` (`TorrentCoreMacDetailRow`) | S22 |
| B-20 | Overlays and Fields | Missing values show as `--`; the baseline uses `—` (TVMaze NUI-056). | `Packages/.../TorrentCorePresentation.swift`, views | S9 |
| B-21 | Overlays and Fields | History shows raw codes: Outcome and Removal Kind as the raw value, Removal Reason as stored (for example `automatic_cleanup`). | History overlay, `TorrentCoreMacHistoryView.swift` (`historyInspector`) | S16 |
| B-22 | Layout | The Service Settings section sidebar is fixed at 210 pt (baseline: starts at 190, operator drags 140–320, remembered). | `TorrentCoreMacServiceSettingsView.swift:145` | |
| B-23 | Layout | Connection has no heading or description; Service Settings has both. Connection shows "Service Address" as the row label and again as the field's hint text. | `TorrentCoreMacConnectionView.swift:73`–`85` | S5, S12 |
| B-24 | Dashboard | No attention bars: the processing-paused and VPN recovery messages are orange text inside the VPN group. Metric cards do not open their views. Cards use an adaptive grid, so their widths change with the window; card text is not one size up. | `TorrentCoreMacDashboardView.swift:201`–`212`, `:266`–`333` | D-04 |
| B-25 | Operator Feedback | Four feedback patterns: toasts (used only for exports; close after 5 s, baseline 6 s), alerts for failures ("Torrent Action Failed", "Log Action Failed", "Service Settings Action Failed"), inline success text in the Torrents filter bar and the Service Settings header, and inline text on Connection. | `TorrentCoreMacTableSupport.swift:460`; `TorrentCoreMacTorrentsView.swift:601`, `:1641`–`1646`; `TorrentCoreMacServiceSettingsView.swift:281`, `:1396`–`1422`; `TorrentCoreMacLogsView.swift:310` | |

API boundary (`A-##`):

| ID | Candidate | Source |
| --- | --- | --- |
| A-01 | Lists of allowed values kept in the UI: torrent states (`TorrentCoreKnownTorrentState`), log levels, History outcomes, and the Service Settings choice lists (seeding stop, cleanup, encryption, VPN recovery modes). History and Logs category, state, and event-type lists already come from the API. | `Packages/.../TorrentCorePresentation.swift:4`; `TorrentCoreMacLogsView.swift:354`–`358`; `TorrentCoreMacHistoryView.swift:536`–`538`; `TorrentCoreMacServiceSettingsView.swift:42`–`62` |
| A-02 | Action availability comes from API flags (`canPause`, `canHold`, and others), except Reset Metadata Session, which the UI allows for any torrent with an ID. The API gives no reason when an action is unavailable. | `Packages/.../TorrentCoreFeatureSession.swift:388`–`440` |
| A-03 | Operator sentences built in the UI from codes: the VPN reason codes in the Processing Paused screen, the Dashboard's VPN status message fallbacks, and the completion-callback state labels. | `TorrentCoreMacComponents.swift:121`–`138`; `TorrentCoreMacDashboardView.swift:253`–`264`; `Packages/.../TorrentCorePresentation.swift:259`–`274` |
| A-04 | Add Magnet checks the magnet link format in the UI before sending. Possibly kept as an operator aid, like TVMaze A-08. | `TorrentCoreMacTorrentsView.swift:2046`–`2062` |

Checked, no candidate: every timestamp in `TorrentCore.Contracts` is a `DateTimeOffset` (59 properties), so the API
already sends an explicit offset; the UI formats in local time.

Code components (`R-##`):

| ID | Candidate | Source |
| --- | --- | --- |
| R-01 | Page sizes are defined twice (app list and Kit enum). | `TorrentCoreMacTableSupport.swift:6`; `Packages/.../TorrentCorePresentation.swift` |
| R-02 | Each table view (Torrents, History, Logs, Peers, Trackers) has its own copy of the sort button, columns menu, export menu, and filter bar. | the four table view files |
| R-03 | Large files: Torrents (2,228 lines), Service Settings (1,560), History (1,543). Split by screen when worked on (baseline R-09). | |

### WebUI2

Not inventoried (D-08). A slice that changes the API lists the WebUI2 callers it updates. The WebUI2 review decisions
the operator tabled on 2026-11-18 are input to the later WebUI2 gap analysis.

## P2 Walkthrough

Not started.

## P3 Findings

Carried in from the TVMaze TorrentCore scan (TVMaze D-33; seen on Production in operator screenshots, 2026-11-22).
Dispositions are decided in P3.

| ID | Scan | Observation | Baseline section | Candidates | Disposition | Status |
| --- | --- | --- | --- | --- | --- | --- |
| TUI-001 | S10 | Dates and times are US style with AM/PM (`11/22/2026 6:24 AM`). | Dates and Times | B-12 | | Proposed |
| TUI-002 | S11 | "Delete logs for completed torrents" is a switch, not a checkbox. | Controls | B-03 | | Proposed |
| TUI-003 | S12 | Connection shows "Service Address" twice. | Layout | B-23 | | Proposed |
| TUI-004 | S16 | History's Removal Reason shows the raw code `automatic_cleanup`. | Overlays and Fields | B-21 | | Proposed |
| TUI-005 | S22 | Overlay fields don't line up: Info Hash sits out of line, and the Torrent ID label appears below its value. | Overlays and Fields | B-19 | | Proposed |
| TUI-006 | S23 | The Torrents overlay uses a different colour scheme (plain grey buttons where TVMaze uses the orange accent). | Colours | B-01 | | Proposed |

Not Pursued: none yet.

## P4 Fix Slices

Each slice: the operator agrees its scope and says when to start; it is built, deployed, and verified in Production
before the next (D-06).

| # | Slice | Contents | Touches | Status |
| --- | --- | --- | --- | --- |
| 1 | Service start-up and priority | D-10: `ProcessType` `Standard`; start each service once; launchers hold early stop signals; port-owner check in DMG apply and verify and in `install-launch-agents.zsh` | Deployment scripts, launchers, LaunchAgent templates; Test (flat), Dick, Tom | Deployed: Test (flat) and Dick (Shared DMG `startup-and-priority`); priority 20 confirmed on both |

## P5 Notes And Gap List

Not started. Proposed baseline changes to take back to TVMaze are listed here.

## P6 Acceptance And Follow-ups

Not started. Planned follow-up: a WebUI2 gap analysis against the baseline (D-08).

## Open Questions

Deployment (D-09). Source evidence, 2026-12-04: every TorrentCore LaunchAgent template uses `ProcessType`
`Background`; every install path runs `launchctl bootstrap` then `kickstart -k` (bundle `install.zsh` for Service and
WebUI2, `Scripts/install-launch-agents.zsh`, `ManageTorrentCoreLaunchAgents.zsh` start and restart, and the DMG
deployer's rollback); both launchers drop a stop signal that arrives before the child exists. TVMaze changed resident
services to `ProcessType` `Standard` on 2026-11-26 (`d40a372e`) and fixed the same start sequence and launcher in
slice 10d (`5d364322`).

| ID | Question | Answer |
| --- | --- | --- |
| Q-01 | Which services move to `ProcessType` `Standard`: Service only, or Service and WebUI2? | Service and WebUI2 (operator, 2026-12-04). |
| Q-02 | Does the Service also get `LowPriorityIO` (it writes the torrent data), like TVMaze FileOpsAgent? | No `LowPriorityIO` (operator, 2026-12-04). |
| Q-03 | Does TorrentCore take all three parts of TVMaze's start-once fix (plain `kickstart` after `bootstrap`, launcher holds early stop signals, apply and verify check the port owner), or only some? | All three (operator, 2026-12-04). |
| Q-04 | Test (Intel): keep the flat `deploy-all-intel.zsh` and carry the same changes into it, or add a Test installation and Intel support to the DMG process like TVMaze, or something else? | Keep the flat deploy and carry the same changes into it (operator, 2026-12-04). |
| Q-05 | Where is `deploy-all-intel.zsh` run today: on CA-Server, or from CA-Desktop with access to CA-Server's folder? | `deploy-all-intel.zsh` runs on CA-Desktop; the operator then runs `install-launch-agents.zsh` by hand on CA-Server (operator, 2026-12-04). |
| Q-06 | How was "priority 20" checked on TVMaze, so TorrentCore acceptance uses the same check? | `ps -o pri` (operator, 2026-12-04). |
| Q-07 | Which installations get the change in this round: Test, Dick (Production), Tom? | All three (operator, 2026-12-04). |

## Progress Log

| Date | Entry |
| --- | --- |
| 2026-12-04 | Read the baseline and the TVMaze UI-009 documents. Operator approved this document's outline (D-07). P1 Native first pass recorded from source: 25 behaviour, 4 API-boundary, and 3 reuse candidates. Scan items S10–S12, S16, S22, and S23 recorded as TUI-001–TUI-006. No code changed. |
| 2026-12-04 | Committed on the branch as `1f15e58` (operator approved). Operator decision D-08: WebUI2 changes only when an API change needs it; other WebUI2 alignment is later work. The P1 WebUI2 inventory is dropped. |
| 2026-12-04 | Operator finished the P1 review; P1 done. Before P2, the operator asked to review the deployment process (ARM DMG and Intel Test), including the LaunchAgent priority change TVMaze made on 2026-11-26. |
| 2026-12-04 | Operator decision D-09: the deployment changes are done inside UI-001. Questions Q-01–Q-07 recorded. |
| 2026-12-04 | Q-01 answered: Service and WebUI2 both move to `ProcessType` `Standard`. |
| 2026-12-04 | Q-02 answered: the Service gets no `LowPriorityIO`. |
| 2026-12-04 | Q-03 answered: TorrentCore takes all three parts of the start-once fix. |
| 2026-12-04 | Q-04 answered: Test keeps the flat Intel deploy, with the same changes. |
| 2026-12-04 | Q-05 answered: `deploy-all-intel.zsh` runs on CA-Desktop; `install-launch-agents.zsh` is run by hand on CA-Server. |
| 2026-12-04 | Q-06 answered: priority is checked with `ps -o pri`. |
| 2026-12-04 | Baseline on Production CA-Desktop (read-only `ps -axo pid,pri,nice,comm`): the TorrentCore Service and WebUI2 launchers and their runtime children run at priority 4; TVMaze APIComplete and WebUI-2 (launchers and children) at 20. |
| 2026-12-04 | Q-07 answered: Test, Dick, and Tom all get the deployment change. Q-01–Q-07 are answered. |
| 2026-12-04 | Slice 1 proposed; operator added the port check to `install-launch-agents.zsh` for Test. Scope recorded as D-10. Implementation waits for the operator's start. |
| 2026-12-04 | Operator started slice 1. In source: four LaunchAgent templates use `ProcessType` `Standard`; bundle `install.zsh`, `install-launch-agents.zsh`, `ManageTorrentCoreLaunchAgents.zsh` start, and deployer rollback use a plain `kickstart` after `bootstrap`; both launchers hold stop signals across `fork`; the deployer's verify (run by apply and verify) and `install-launch-agents.zsh` fail naming a process outside the launchd tree that holds the port. Local evidence: early-stop test with the launcher and a stand-in helper, 300 `SIGTERM`s each, old Service launcher dropped 48 and old WebUI2 launcher 31, fixed launchers 0; new `tests/test_launch_agent_ownership.py` plus the existing deploy and Intel-script tests, 39 passed; `zsh -n` and bundle-plist `plutil -lint` passed. No launchd, real port, or installation was touched. |
| 2026-12-04 | Operator approved both strict port checks as built: DMG apply and verify fail when no listener is visible after health passes, and `install-launch-agents.zsh` fails when nothing listens within 60 seconds. Operator asked for a guided installer and detailed apply progress in the Dick, Tom, and Shared DMGs, as TVMaze has, before slice 1 is tested; Test keeps the flat deploy. |
| 2026-12-04 | Operator approved the guided-installer plan: a step passes on exit code, the separate Backup step stays, and progress is for apply only. In source: `guided-install.zsh` and `Tools/torrentcore_guided_install.py` in the DMG (machine check for Dick and Tom, y/n per step, live output, stop on failure, choose the next step, private session log under `~/TorrentCore/.deploy/guided/`); timestamped apply progress on stderr with `Still working` every 15 seconds and the failed step named. New `tests/test_guided_install.py`; 58 script tests passed; a pseudo-terminal run against a stand-in package and temporary home passed. Runbook, README, and README-FIRST wording waits for operator agreement. |
| 2026-12-04 | Operator approved the Runbook, README, and README-FIRST wording for the guided installer; written into `generate-package-docs.py` and `build-package-dmg.zsh`. Sample Dick and Shared docs rendered as agreed; 58 script tests passed. `deploy-all-intel.zsh` for Test is unchanged. |
| 2026-12-04 | Committed as `fa4095c` (operator approved). Operator decisions: slice 1 is tested on Test (CA-Server, flat deploy) before any DMG; from now on every DMG creation gets consistently updated version and build numbers. |
| 2026-12-04 | Test (CA-Server): a first deploy at 13:35 ran from the main checkout (`cf62fcd`, without slice 1), so Test got the old scripts and templates and stayed at priority 4. Redeployed from the branch worktree; `install-launch-agents.zsh all` at 13:41. Operator: `ps -o pri` shows 20 for the TorrentCore processes. Read-only check over the mounted volume: both installed LaunchAgents use `ProcessType` `Standard`, and the deployed `install-launch-agents.zsh` has the port check and no `kickstart -k`. The WebUI2 LaunchAgent was installed after the Service's port check, so that check passed; the WebUI2 port-check output was not reported. The launcher fix, guided installer, and apply progress wait for the first DMG. |
| 2026-12-04 | Operator decisions: Service, WebUI2, and Native UI keep separate versions (WebUI2 will progress differently); an enhancement raises the minor version. First slice 1 DMG: Service `1.1.0` build `18`, WebUI2 `1.0.0` build `18` (its bundle changed), Native unchanged at `1.1.0` build `18`. In source: Service csproj and app scripts, WebUI2 app scripts, staging reads each app's version from its bundle into `release.json` (no shared `componentVersion`), verify compares the Service entry, `installed.json` and the README show both. .NET build passed (only the existing NU1903 warnings); .NET tests 478 Service and 33 WebUI2 passed (temporary storage roots); 62 script tests passed. |
| 2026-12-04 | Operator approved a fast-forward of `main` to `ce92450` (done; not pushed) and one Shared DMG for any macOS Arm64 installation: `TorrentCore.2026.12.04.shared.startup-and-priority`, built by the operator from the main checkout. Installed on Dick Production (CA-Desktop). Operator `ps -o pri`: Service and WebUI2 launchers and their runtime children at 20 (were 4); the Native UI at 46. Guided-installer, verify, and port-check output were not reported. |
