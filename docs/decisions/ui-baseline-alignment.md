# UI Baseline Alignment (UI-001)

## Purpose And Status

Review TorrentCore Native against the
[Native UI Baseline](https://github.com/dkluis/TVMaze/blob/master/docs/native-ui-baseline.md) (accepted 2026-12-03,
TVMaze D-35), then fix the gaps in small slices. WebUI2 changes only when an API change needs it (D-08). The
process follows TVMaze UI-009 ([progress](https://github.com/dkluis/TVMaze/blob/master/docs/decisions/native-ui-baseline-progress.md),
[inventory](https://github.com/dkluis/TVMaze/blob/master/docs/decisions/native-ui-baseline-inventory.md),
[findings](https://github.com/dkluis/TVMaze/blob/master/docs/decisions/native-ui-baseline-findings.md)). Work-queue
item: [UI-001](../work-queue.md#user-interface).

Status: **P2 done** (2026-12-04): all six sittings walked on Production; findings TUI-007–TUI-044 recorded. **P3 done** (2026-12-05): dispositions agreed, slices 2–11 planned. Next: P4 slice 2 (Colours). Branch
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
| D-11 | 2026-12-04 | P2 procedure (as TVMaze D-22, D-23, D-30). The operator drives the installed Native app on Production and sends screenshots; Claude never drives the app or acts on the computer. Looking only: nothing is saved, deleted, run, or restarted for the review, and anything changed to see a behaviour is put back (D-05). One sidebar destination per sitting; for each screen Claude lists what to check (the P1 candidates plus what the screenshots raise). Operator comments go in as findings directly. Claude's comments are labelled **Seen** (a plain fact on screen), **Question** (Claude doesn't know why), or **Proposal** (Claude's opinion), at most about 5 per screen, source-checked, and never about operator data (names, paths, settings values). The operator marks each keep, drop, or explain more; kept items become `TUI-###`, status Proposed, seen on Production; dropped items go to Not Pursued with a one-line reason and are not raised again. P2 only captures problems; dispositions wait for P3. |
| D-12 | 2026-12-05 | P3 procedure (as TVMaze P3, 2026/11/22). One batch at a time; Claude proposes a disposition per finding with a one-line reason, the operator agrees or changes each, and findings with one fix are merged. Dispositions: **Fix in Native**; **Fix in Service** (Service and API change; WebUI2 updated in the same slice so it keeps working, D-08); **Keep as is** (with reason; not raised again); **Decide later** (with what it waits for); **After baseline** (new content, a work-queue item). A decision that changes a baseline rule is noted in the TVMaze baseline after the operator agrees. Batches: 1 values and wording; 2 tables and filter bars; 3 overlays and fields; 4 Service and API; 5 Settings, Connection, and Add Magnet; 6 colours and Dashboard; 7 P4 slices. P1 candidates with no finding are decided in their batch too (operator, 2026-12-05): 2 B-06, B-07, B-08, B-11, R-01, R-02; 3 B-15, B-18; 4 A-01, A-02, A-04; 5 B-25 and B-02 (as TUI-045); 7 R-03. |

## Phases

| Phase | Activity | Output | Status |
| --- | --- | --- | --- |
| P1 | Inventory Native from source, screen by screen, against the baseline | [P1 Inventory](#p1-inventory) | Done (2026-12-04): operator review done |
| P2 | Walkthrough using the operator's Production screenshots | [P2 Walkthrough](#p2-walkthrough) | Done (2026-12-04): six sittings, TUI-007–TUI-044 |
| P3 | Findings, each with a disposition the operator agrees one at a time | [P3 Findings](#p3-findings) | Done (2026-12-05): every finding and candidate has a disposition; slices 2–11 planned |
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

Procedure: D-11. Sittings, in order:

| Sitting | Destination | Screens | Status |
| --- | --- | --- | --- |
| 0 | Pre-check | About TorrentCore (installed Native version and build) | Done: Native `1.1.0` (18), same as the branch source; the Dashboard shows Service `1.1.0`, build `ce92450b3181` |
| 1 | Dashboard | Normal size, plus one at the minimum window size (1,000 × 650) | Done: TUI-007–TUI-013 |
| 2 | Torrents | List, overlay, Peers and Trackers sheets, Add Magnet sheet (opened, not submitted) | Done: TUI-014–TUI-023 |
| 3 | History | List, overlay, abandoned-records bar if shown | Done: TUI-024–TUI-029; C-16 not pursued |
| 4 | Logs | List and overlay | Done: TUI-030–TUI-034 |
| 5 | Service Settings | Each group; nothing saved, restarted, or cleaned up | Done: TUI-035–TUI-040 |
| 6 | Connection and App Settings | Profile list and editor; Appearance, Refresh, Connections | Done: TUI-041–TUI-044 |

Sitting 1 checks: B-24 (attention bars, cards that open views, card widths on resize), B-12 and TUI-001 (dates in
Recent Lifecycle Events), B-20 (`--` for missing values), B-01 (accent and orange status text), B-07 (visible effect of
Refresh ⌘R), A-03 (VPN status wording), and the minimum window size.

### Sitting 1 Comments (Claude)

Seen on Production, 2026-12-04. Evidence for existing items: dates are `12/4/2026 3:16 PM` (TUI-001, B-12); missing
values show `--` (B-20); the status bar shows the profile, address, and Connected but no last-refreshed time, which the
TVMaze Dashboard has (B-07); there are no attention bars and the metric cards do not open views (B-24).

All five kept by the operator (2026-12-04) as TUI-009–TUI-013.

| ID | Label | Comment | Source |
| --- | --- | --- | --- |
| C-01 | Seen | Metric cards have a small grey title and a white value on a grey box; no orange label or subtitle line as on the TVMaze cards. | `TorrentCoreMacComponents.swift:62`–`75` |
| C-02 | Seen | "Current Transfer" is a large bold heading outside a box; Service, VPN Connection, Torrent States, Capacity & Startup Recovery, and Recent Lifecycle Events use small group-box titles. | `TorrentCoreMacDashboardView.swift:268`–`270` |
| C-03 | Seen | At full width, Service, VPN Connection, and Capacity & Startup Recovery stay narrow on the left, while Torrent States and Recent Lifecycle Events span the window; cards stop at 260 pt, leaving most of the row empty. At the small window the state cards fill rows of three. | `TorrentCoreMacDashboardView.swift:8`–`10` |
| C-04 | Seen | Lifecycle events show their raw type codes as titles (`torrent.logs.orphaned_deleted`, `service.startup.ready`) with a lowercase category under them. | `TorrentCoreMacDashboardView.swift:376`–`411` |
| C-05 | Seen | A zero transfer rate shows as "Zero KB/s" (the system byte formatter's wording), not `0 KB/s`. | `TorrentCorePresentation.swift:170`–`171` |

### Sitting 2 Comments (Claude)

Torrents empty state, list, overlay, Peers, Trackers, and Add Magnet, compared with the TVMaze Acquired list, overlay, and Add Magnet sheet.
All ten kept by the operator (2026-12-04) as TUI-014–TUI-023. Existing items already
cover the `--` values (B-20), the pagination bar, and the column set, so they are not repeated here.

| # | Label | Comment | Source |
| --- | --- | --- | --- |
| C-06 | Seen | The Name column wraps to two lines, so rows with long names are twice as tall as the others. | `TorrentCoreMacTorrentsView.swift:757` |
| C-07 | Seen | The overlay lists about 26 fields in one run with no group headings; TVMaze groups its overlay fields (Torrent, TorrentCore). | `TorrentCoreMacTorrentsView.swift:1898`–`2042` |
| C-08 | Seen | Pause/Resume, Peers/Trackers, and History/Logs are text-only button pairs above the fields, while Recovery Actions and Remove sit after them; TVMaze has one Actions group with icons after the fields. | `TorrentCoreMacTorrentsView.swift:1771`–`1825`, `1837`–`1882` |
| C-09 | Seen | Torrent ID shows the value with its Copy button stacked under it on the right, so the row is two lines tall and the label lines up with neither. | `TorrentCoreMacComponents.swift:278`–`303` |
| C-10 | Question | Remove from TorrentCore, Remove & Delete Data, Reset Metadata Session, and Retry Completion Callback all open a confirmation, but none ends in "…"; TVMaze shows "Delete…" and "Delete with Data…". Should buttons that ask first end in "…"? | `TorrentCoreMacTorrentsView.swift:540`–`598`, `1847`–`1876` |
| C-11 | Seen | Peers: Endpoint shows the engine's URI text, `ipv4://107.182.123.177:42144/`, with scheme and trailing slash, not `107.182.123.177:42144`. | `MonoTorrentEngineAdapter.cs:452` |
| C-12 | Seen | Peers: Up mixes `28 bytes/s` with `KB/s` and `MB/s` values in the same column (the system byte formatter's wording; see TUI-013). Encryption shows engine names (`PlainText`, `RC4Header`). | `TorrentCorePresentation.swift:170`–`171`, `MonoTorrentEngineAdapter.cs:461` |
| C-13 | Seen | Trackers: Since Scrape shows `256,204,778 hr, 48 min` on every row. That is the engine's "never" value (the largest .NET time span) sent as seconds; Native shows "Never" only when the value is missing. | `MonoTorrentEngineAdapter.cs:503`, `TorrentCoreMacTorrentDiagnosticsView.swift:964`–`971` |
| C-14 | Seen | Trackers: the Tracker column shows tier and position (`1.1`–`1.7`); the Service does not send the tracker address, so trackers cannot be told apart. | `TorrentTrackerDto.cs`, `TorrentCoreMacTorrentDiagnosticsView.swift:721`–`722` |
| C-15 | Seen | Add Magnet: an unlabelled text area, Category below it, and Cancel and Add Magnet at the bottom. TVMaze uses a labelled form (Client, Label, Magnet URI), a close button, and an icon button (Submit Magnet) with no Cancel. | `TorrentCoreMacTorrentsView.swift:2077`–`2125` |

### Sitting 3 Comments (Claude)

History list with the default filters, overlays for an active and a removed record, and the Show Abandoned result.
Existing items already cover US dates (TUI-001), `automatic_cleanup` and other raw codes (TUI-004, B-21), the
three-row filter bar (B-09), the date filters (B-13), the empty message (B-06), Show in Torrents at the bottom
(B-16), and the Torrent ID and Service Instance ID rows (TUI-005, TUI-017), so they are not repeated here.

| # | Label | Comment | Source |
| --- | --- | --- | --- |
| C-16 | Seen | History opens with From and Through both set to today, so the list shows only today's records (18 rows, all 2026/12/04). | `TorrentCoreMacHistoryView.swift:289`–`296` |
| C-17 | Seen | The abandoned count covers all dates (its own query: Outcome Abandoned, no date range, up to 500), but Show Abandoned keeps the current From and Through dates and only sets Outcome. A count of 3 from earlier days would still lead to No History Matches. (Reworded 2026-12-04 after source check.) | `TorrentCoreFeatureSession.swift:997`–`999`, `TorrentCoreMacHistoryView.swift:616`–`631` |
| C-18 | Seen | Downloaded shows "Zero KB" for nothing downloaded (the system byte formatter's wording, as in TUI-013), while Total shows `--`. | `TorrentCorePresentation.swift:163`–`168` |
| C-19 | Seen | The overlay State shows `ResolvingMetadata` while the list shows "Resolving Metadata" for the same record. | `TorrentCoreMacHistoryView.swift:1070`–`1075`, `:687` |
| C-20 | Seen | Overlay values do not line up: short values sit right after their labels, while the callback Summary and the magnet wrap right-aligned at the far edge; the magnet shows the whole URI over six lines with `magnet:?` on a line of its own. | `TorrentCoreMacHistoryView.swift:1053`–`1150`, `:1195`–`1210` |
| C-21 | Seen | The overlay has a Callback Feedback heading (and Payload Rejection when present), but the first nine fields have no heading; the Torrents overlay has no headings at all (TUI-015). | `TorrentCoreMacHistoryView.swift:1069`–`1121` |

### Sitting 4 Comments (Claude)

Logs list with its default filters, the Level, Category, Event Type, and Recent menus, and the overlay for a
connection activity summary. Existing items already cover US dates (TUI-001), Delete Orphaned in the filter bar
(B-09), the From and To filters (B-13), the event type as overlay title (B-15), raw event codes (TUI-012), the
Service Instance ID row (TUI-005, TUI-017), and field alignment (TUI-024), so they are not repeated here.

| # | Label | Comment | Source |
| --- | --- | --- | --- |
| C-22 | Seen | Two row controls: Recent (100 to 5,000, how many entries are loaded from the Service) in the filter bar, and Rows (25 to 250, page size) at the bottom, so the list reads "1–250 of 1,000" over 4 pages. | `TorrentCoreMacLogsView.swift:387`–`394`, `:588` |
| C-23 | Seen | The Category menu lists lowercase keys (`engine`, `runtime`, `vpn`), and the Event Type menu lists raw codes (`runtime.connection.activity_summary`). | `TorrentCoreMacLogsView.swift:376`–`380`, `:875` |
| C-24 | Seen | A connection activity summary shows Torrent ID `--` with Copy greyed and no Show Torrent or Show History, although the message names the torrent and Details holds its `TorrentId`. The Service puts the ID only in Details for this event. | `MonoTorrentEngineAdapter.cs:4118`–`4141`, `TorrentCoreMacLogsView.swift:713`–`738` |
| C-25 | Seen | Details shows the raw JSON as one wrapped block, not indented or split into fields. | `TorrentCoreMacLogsView.swift:740`–`746` |

### Sitting 5 Comments (Claude)

All nine Service Settings groups, compared with the TVMaze Controls view. Existing items already cover the switches
(TUI-002, B-03), the fixed section sidebar (B-22, now TUI-035), the Cleanup date fields (TUI-001, B-12, B-13), and
inline status text in the header (B-25), so they are not repeated here. Setting values are operator data and are not
commented on.

| # | Label | Comment | Source |
| --- | --- | --- | --- |
| C-26 | Seen | Seven groups use the system grouped form, which sits as a narrow centred column with empty space on both sides; Categories and Cleanup are left-aligned and use the full width. TVMaze Controls fills the width with left-aligned groups. | `TorrentCoreMacServiceSettingsView.swift:165`–`178` |
| C-27 | Seen | Editable values in the grouped form show as plain right-aligned text with no field border, so they look the same as read-only rows such as Applied peer exchange. | `TorrentCoreMacServiceSettingsView.swift:377`–`392`, `:572` |
| C-28 | Seen | Categories columns have fixed widths (Download Root 300 pt, others 70–150 pt), so longer download paths are cut off and the table does not grow with the window. | `TorrentCoreMacServiceSettingsView.swift:903`–`940` |
| C-29 | Seen | Restart Service and the three Cleanup delete buttons ask first but do not end in "…" (as TUI-018). | `TorrentCoreMacServiceSettingsView.swift:247`–`252`, `:764`–`817`, `:1445`–`1462` |
| C-30 | Seen | Engine rate limits are entered in bytes per second with "(0 = unlimited)" in the label, while the rest of the app shows rates in KB/s and MB/s. | `TorrentCoreMacServiceSettingsView.swift:538`–`544` |

### Sitting 6 Comments (Claude)

Connection with a saved and a new profile, and the App Settings window, compared with TVMaze Connection and Settings
(Appearance, Notifications). Existing items already cover the missing Connection heading and the doubled "Service
Address" (TUI-003, B-23), grey buttons where TVMaze uses orange (TUI-006, B-01), the missing Text Size setting (B-02),
and the Auto Refresh switch (B-03), so they are not repeated here.

| # | Label | Comment | Source |
| --- | --- | --- | --- |
| C-31 | Seen | The Connection status row shows the app's current connection, not the selected profile, so a new unsaved connection also shows "Connected". | `TorrentCoreMacConnectionView.swift:105`–`107`, `:197`–`215` |
| C-32 | Seen | "Connected" has nothing under it; TVMaze shows the connected system's contract version below its status. | `TorrentCoreMacConnectionView.swift:211`–`213` |
| C-33 | Seen | App Settings is a separate fixed 520 × 440 window that must scroll to reach Connections; TVMaze Settings is a sidebar destination in the main window with its own section list (Appearance, Notifications). | `TorrentCoreMacApp.swift:85`–`88`, `TorrentCoreMacSettingsView.swift:122` |
| C-34 | Seen | App Settings changes apply at once, with no Revert or Save; TVMaze Settings has Revert and Save in its header. | `TorrentCoreMacSettingsView.swift:36`–`85` |

## P3 Findings

Carried in from the TVMaze TorrentCore scan (TVMaze D-33; seen on Production in operator screenshots, 2026-11-22).
Dispositions are decided in P3.

| ID | Scan | Observation | Baseline section | Candidates | Disposition | Status |
| --- | --- | --- | --- | --- | --- | --- |
| TUI-001 | S10 | Dates and times are US style with AM/PM (`11/22/2026 6:24 AM`). | Dates and Times | B-12 | Fix in Native: the one timestamp formatter shows local `yyyy-MM-dd HH:mm:ss` (24-hour) and `yyyy-MM-dd` for dates; durations show `HH:mm:ss` (B-14); History and Logs date filters become one `yyyy-MM-dd HH:mm:ss` control per bound (B-13), From `00:00:00` and To `23:59:59` by default; operator confirmed the date ranges need time (P3, 2026-12-05) | Agreed |
| TUI-002 | S11 | "Delete logs for completed torrents" is a switch, not a checkbox. | Controls | B-03 | Fix in Native, with B-03: every on/off setting is a checkbox with a visible outline, labelled with the checked meaning (Service Settings switches and App Settings Auto Refresh) (P3, 2026-12-05) | Agreed |
| TUI-003 | S12 | Connection shows "Service Address" twice. | Layout | B-23 | Fix in Native, with B-23: Connection gets a heading and one-line description (wording agreed in the slice); "Service Address" appears once as the label; the hint text shows an example address (P3, 2026-12-05) | Agreed |
| TUI-004 | S16 | History's Removal Reason shows the raw code `automatic_cleanup`. | Overlays and Fields | B-21 | Fix in Native, merged with TUI-027: History codes show as words, as the list already shows State; presentation only, storage unchanged (D-31) (P3, 2026-12-05) | Agreed |
| TUI-005 | S22 | Overlay fields don't line up: Info Hash sits out of line, and the Torrent ID label appears below its value. | Overlays and Fields | B-19 | Fix in Native: merged into TUI-024 (P3, 2026-12-05) | Agreed |
| TUI-006 | S23 | The Torrents overlay uses a different colour scheme (plain grey buttons where TVMaze uses the orange accent). | Colours | B-01 | Fix in Native: merged into TUI-007 (overlay buttons use the orange accent) (P3, 2026-12-05) | Agreed |
| TUI-007 | P2-1 | Operator: the Dashboard does not look or feel like the TVMaze Dashboard; it is only black and white (TVMaze Dashboard screenshot as reference). | Dashboard, Colours | B-01, B-24 | Fix in Native, merged with B-01 and TUI-006: one TorrentCore colour definition with the baseline roles (orange accent, warning orange, error red, success green, Production blue, Test red), no literal colours in views; tables without row stripes, thin separators; light-mode content background `#FBF9F6`; checked in light and dark (P3, 2026-12-05) | Agreed |
| TUI-008 | P2-1 | Operator: the Dashboard has rolling data at the bottom (Recent Lifecycle Events, up to 12 entries, refreshed while visible); the TVMaze Dashboard has no event feed. | Dashboard | B-24 | Fix in Native: the Recent Lifecycle Events feed leaves the Dashboard (TVMaze has none; the events are in Logs); a Logs card opens Logs for today (operator agreed all, including this option) (P3, 2026-12-05) | Agreed |
| TUI-009 | P2-1 C-01 | Metric cards have a small grey title and a white value on a grey box; no orange label or subtitle line as on the TVMaze cards. | Dashboard, Colours | B-01, B-24 | Fix in Native: cards per the baseline (one-line orange header, header and details one text size up, each card opens its view already filtered, with TUI-034's Dashboard part) (P3, 2026-12-05) | Agreed |
| TUI-010 | P2-1 C-02 | "Current Transfer" is a large bold heading outside a box; the other Dashboard groups use small group-box titles. | Dashboard, Layout | B-24 | Fix in Native: merged into TUI-011; Current Transfer becomes a panel with the same title style (P3, 2026-12-05) | Agreed |
| TUI-011 | P2-1 C-03 | At full width, Service, VPN Connection, and Capacity & Startup Recovery stay narrow on the left while Torrent States and the events span the window; cards stop at 260 pt and leave most of the row empty. | Dashboard, Layout | B-24 | Fix in Native, merged with TUI-010 and B-24: attention bars across the top (processing paused, VPN recovery), then one row of stat cards filling the row, then panels lined up and as wide as the bars; a layout mock is agreed in the slice before building (P3, 2026-12-05) | Agreed |
| TUI-012 | P2-1 C-04 | Lifecycle events show raw type codes as titles (`torrent.logs.orphaned_deleted`) with a lowercase category under them. | Overlays and Fields | B-21, A-03 | Closed with TUI-008: the event feed leaves the Dashboard (P3, 2026-12-05) | Agreed |
| TUI-013 | P2-1 C-05 | A zero transfer rate shows as "Zero KB/s", not `0 KB/s`. Operator note (2026-12-04): a zero rate should probably show as `--`. | Overlays and Fields | | Fix in Native, merged with TUI-026 and the units part of TUI-020: the byte formatter shows a zero rate as `—`, never shows a bytes unit (smallest unit KB), and shows a zero size as `0 KB`; every missing value changes from `--` to `—` (B-20, TVMaze NUI-056) (P3, 2026-12-05) | Agreed |
| TUI-014 | P2-2 C-06 | The Torrents Name column wraps to two lines, so rows with long names are twice as tall. | Tables | B-10 | Fix in Native: Name shows on one line; the overlay shows the full name (TVMaze D-28) (P3, 2026-12-05) | Agreed |
| TUI-015 | P2-2 C-07 | The Torrents overlay lists about 26 fields in one run with no group headings; TVMaze groups them (Torrent, TorrentCore). | Overlays and Fields | B-16, B-19 | Fix in Native, merged with TUI-029: Torrents, History, and Logs overlay fields in headed groups, in tinted boxes as in TVMaze; group names proposed in the slice for operator agreement (P3, 2026-12-05) | Agreed |
| TUI-016 | P2-2 C-08 | Pause/Resume, Peers/Trackers, and History/Logs are text-only button pairs above the fields; TVMaze has one Actions group with icons after the fields. | Overlays and Fields | B-04, B-16 | Fix in Native, merged with B-16 and B-04: Related Data group at the top (Torrents: Peers, Trackers, History, Logs; History: Show in Torrents, Logs; Logs: Show Torrent, Show History); Actions group with icons at the bottom, Recovery Actions included, then Remove; Make Next, Hold, Release Hold, Resume Next, and Resume on Hold stay visible and greyed when unavailable; the reason hover note waits for A-02 (batch 4) (P3, 2026-12-05) | Agreed |
| TUI-017 | P2-2 C-09 | Torrent ID's Copy button is stacked under the value, so the row is two lines tall and the label lines up with neither. | Overlays and Fields | B-17, B-19, TUI-005 | Fix in Native: merged into TUI-024 (P3, 2026-12-05) | Agreed |
| TUI-018 | P2-2 C-10 | Remove from TorrentCore, Remove & Delete Data, Reset Metadata Session, and Retry Completion Callback ask first but do not end in "…" (TVMaze: "Delete…", "Delete with Data…"). | Controls | | | Not Pursued |
| TUI-019 | P2-2 C-11 | Peers Endpoint shows the engine's URI text (`ipv4://107.182.123.177:42144/`). Service sends it as-is. | Tables | | Fix in Service: Endpoint sent as `address:port` (IPv6 in brackets) instead of the engine's URI text; WebUI2 shows what it receives, so it needs no code change (P3, 2026-12-05) | Agreed |
| TUI-020 | P2-2 C-12 | Peers Up mixes `bytes/s` with `KB/s` and `MB/s`; Encryption shows engine names (`PlainText`, `RC4Header`). | Tables | TUI-013 | Units: Fix in Native, merged into TUI-013. Encryption names: Keep as is; they are the engine's protocol names, shown only in the Peers diagnostics sheet (P3, 2026-12-05) | Agreed |
| TUI-021 | P2-2 C-13 | Trackers Since Scrape shows `256,204,778 hr, 48 min` for a tracker never scraped: the Service sends the engine's largest time span as seconds instead of no value. | Dates and Times | B-14 | Fix in Service: when the engine's value means never, Since Scrape and Since Announce are sent with no value; Native already shows "Never"; the slice checks what WebUI2 shows (P3, 2026-12-05) | Agreed |
| TUI-022 | P2-2 C-14 | The Trackers Tracker column shows only tier and position (`1.1`); the Service does not send the tracker address. | Tables | | Fix in Service: the tracker's host and port (never the full address, which can hold a private passkey) are added to the tracker data and shown in Native; WebUI2 keeps working without the field, so it is not changed (D-08) (P3, 2026-12-05) | Agreed |
| TUI-023 | P2-2 C-15 | Add Magnet has an unlabelled text area, Category below it, and Cancel and Add Magnet buttons; TVMaze uses a labelled form, a close button, and an icon Submit Magnet button. | Layout | B-04 | Fix in Native: labelled form (Category and Magnet URI labels on the left), a close button with Esc instead of Cancel, Add Magnet keeps its name and gets an icon; Category starts on TV (operator); what happens when no enabled TV category exists is decided in the slice (P3, 2026-12-05) | Agreed |
| TUI-024 | P2-3 | Operator: overlays do not left-align their field names the way TVMaze overlays do. | Overlays and Fields | B-19, TUI-005, TUI-017 | Fix in Native, merged with TUI-005, TUI-017, TUI-028, B-19, and B-17: one shared overlay field row, label left and value right on one line across the overlay width; Copy beside its value; Info Hash gets Copy; long values (callback Summary, magnet) start under their label and wrap left-aligned, the magnet capped at three lines with Copy Magnet beside its label (P3, 2026-12-05) | Agreed |
| TUI-025 | P2-3 C-17 | The History abandoned count covers all dates, but Show Abandoned keeps the current date range, so a non-zero count can lead to No History Matches. | Tables | B-09 | Fix in Native: Show Abandoned sets Outcome to Abandoned and turns off From and Through, so the list shows what the count counts (P3, 2026-12-05) | Agreed |
| TUI-026 | P2-3 C-18 | History Downloaded shows "Zero KB" when nothing was downloaded, while Total shows `--`. | Overlays and Fields | TUI-013, B-20 | Fix in Native: merged into TUI-013 (zero size shows `0 KB`) (P3, 2026-12-05) | Agreed |
| TUI-027 | P2-3 C-19 | The History overlay State shows `ResolvingMetadata` while the list shows "Resolving Metadata". | Overlays and Fields | B-21, TUI-004 | Fix in Native: merged into TUI-004 (P3, 2026-12-05) | Agreed |
| TUI-028 | P2-3 C-20 | History overlay values do not line up: short values sit after their labels, long values wrap right-aligned at the far edge, and the magnet takes about six lines with `magnet:?` on its own line. | Overlays and Fields | B-19, TUI-024 | Fix in Native: merged into TUI-024 (P3, 2026-12-05) | Agreed |
| TUI-029 | P2-3 C-21 | The History overlay has headings for Callback Feedback (and Payload Rejection) but none for its first nine fields; the Torrents overlay has none. | Overlays and Fields | B-16, TUI-015 | Fix in Native: merged into TUI-015 (P3, 2026-12-05) | Agreed |
| TUI-030 | P2-4 C-22 | Logs has two row controls: Recent (100 to 5,000 entries loaded from the Service) and Rows (25 to 250 per page), so the list reads "1–250 of 1,000" over 4 pages. | Tables | B-05 | Fix in Native (and the Service if its API needs it, settled in the slice): Logs drops Recent and loads by date range like History, default today; History and Logs load the whole range with no row-count limit (operator); Rows offers 25, 50, 100, 250, 1000, 5000 everywhere (B-05), defined once (R-01) (P3, 2026-12-05) | Agreed |
| TUI-031 | P2-4 C-23 | The Logs Category menu lists lowercase keys (`engine`, `runtime`), and the Event Type menu lists raw codes. | Overlays and Fields | B-21, TUI-012 | Categories: Fix in Native, shown capitalised (display only). Event types: Keep as is; they are the log's identity, shown in the Event column and named in troubleshooting.md (P3, 2026-12-05) | Agreed |
| TUI-032 | P2-4 C-24 | Connection activity summary logs show Torrent ID `--` and no Show Torrent or Show History: the Service writes the torrent's ID only into Details for this event. | Overlays and Fields | B-16 | Fix in Service: the connection activity summary sets the log's Torrent ID; new entries only, existing rows unchanged (as TVMaze NUI-051) (P3, 2026-12-05) | Agreed |
| TUI-033 | P2-4 C-25 | Logs Details shows the raw JSON as one wrapped block, not indented or split into fields. | Overlays and Fields | | Fix in Native: Logs Details shows the JSON indented, one key per line, monospace; keys as the Service writes them (P3, 2026-12-05) | Agreed |
| TUI-034 | P2-4 | Operator: TVMaze offers many ways to switch to another view already set to the related rows; TorrentCore has few of these links. | Overlays and Fields | B-16, B-24 | Overlay part: Fix in Native, each overlay links to all its related views (TVMaze NUI-046), including History → Logs. Dashboard part: Fix in Native, cards open their views already filtered (TUI-009) (P3, 2026-12-05) | Agreed |
| TUI-035 | P2-5 | Operator: the Service Settings section sidebar cannot be resized, and it should be. | Layout | B-22 | Fix in Native, with B-22: the section sidebar starts at 190 pt, drags between 140 and 320 pt, and remembers its width (P3, 2026-12-05) | Agreed |
| TUI-036 | P2-5 C-26 | Seven Service Settings groups sit as a narrow centred column; Categories and Cleanup are left-aligned and full width. TVMaze Controls fills the width with left-aligned groups. | Layout | B-22 | Keep as is: TVMaze has the same split (Settings forms centred; Controls and Cleanup full width); forms stay centred, table-like pages use the full width (P3, 2026-12-05) | Keep as is |
| TUI-037 | P2-5 C-27 | Editable values in the Service Settings grouped form show as plain right-aligned text with no field border, like read-only rows. | Controls | | Keep as is: TVMaze's grouped forms show editable values the same way; borders would be a new baseline rule for both products (P3, 2026-12-05) | Keep as is |
| TUI-038 | P2-5 C-28 | Categories columns have fixed widths (Download Root 300 pt), so longer paths are cut off and the table does not grow with the window. | Tables | B-10 | Fix in Native: the Categories Download Root field grows with the window; the other fields keep their widths (P3, 2026-12-05) | Agreed |
| TUI-039 | P2-5 C-29 | Restart Service and the three Cleanup delete buttons ask first but do not end in "…". | Controls | TUI-018 | | Not Pursued |
| TUI-040 | P2-5 C-30 | Engine rate limits are entered in bytes per second with "(0 = unlimited)" in the label; the rest of the app shows KB/s and MB/s. | Overlays and Fields | TUI-013, TUI-020 | Fix in Native: rate limits are entered and shown in KB/s and converted to bytes per second on save; the Service keeps bytes per second; 0 = unlimited stays (P3, 2026-12-05) | Agreed |
| TUI-041 | P2-6 C-31 | The Connection status row shows the app's current connection, not the selected profile, so a new unsaved connection also shows "Connected". | Layout | B-23 | Fix in Native: the status row describes the selected connection: the active one shows its live state, any other shows not-in-use until Test Connection, then the test result (wording agreed in the slice) (P3, 2026-12-05) | Agreed |
| TUI-042 | P2-6 C-32 | "Connected" has nothing under it; TVMaze shows the connected system's contract version below its status. | Layout | B-23 | Fix in Native: the Service version and build show under "Connected" (already loaded for the Dashboard) (P3, 2026-12-05) | Agreed |
| TUI-043 | P2-6 C-33 | App Settings is a separate fixed 520 × 440 window that must scroll to reach Connections; TVMaze Settings is a sidebar destination in the main window with its own section list. | Layout | B-02 | Fix in Native, with TUI-044: Settings becomes a sidebar destination in the main window with a section list (Appearance, Refresh), heading, and description; ⌘, opens it; the read-only Connections group goes (P3, 2026-12-05) | Agreed |
| TUI-044 | P2-6 C-34 | App Settings changes apply at once, with no Revert or Save; TVMaze Settings has Revert and Save in its header. | Controls | | Fix in Native: merged into TUI-043; edits are kept with Save and undone with Revert (P3, 2026-12-05) | Agreed |
| TUI-045 | P3 (B-02) | Operator: text size. Native has no Text Size setting or View menu commands and uses two fixed font sizes; TVMaze has a five-step Text Size setting with Make Text Bigger and Smaller (⌘+ / ⌘−). | Text Size | B-02 | Fix in Native, as the baseline Text Size section: five sizes in Settings → Appearance, View → Make Text Bigger (⌘+), Make Text Smaller (⌘−), and Actual Size; all text uses shared styles; controls follow the size; column widths do not change (P3, 2026-12-05) | Agreed |
| TUI-046 | P4 slice 6 test | Operator: the main navigation sidebar cannot be resized. It is a fixed 220 pt since the July "Stabilize macOS split layout" change (`b4492fa`), which replaced the split view to stop a macOS 27 crash on restoring it after a connection was saved; TVMaze's main sidebar drags between 190 and 280 pt. | Layout | TUI-035 | Fix in Native, in slice 10 with TUI-035: one shared drag handle, as TVMaze's section sidebar, 190–280 pt, width remembered; the fixed stack layout stays, so the macOS 27 fix is kept (operator, 2026-12-06) | Agreed |

Candidate dispositions (P1 candidates with no finding, D-12):

| Candidate | Disposition | Status |
| --- | --- | --- |
| B-05 | Fix in Native: merged into TUI-030 (Rows 25, 50, 100, 250, 1000, 5000 in every table) (P3, 2026-12-05) | Agreed |
| R-01 | Fix in Native: merged into TUI-030 (page sizes defined once) (P3, 2026-12-05) | Agreed |
| B-11 | Superseded by TUI-030: History and Logs load the whole date range with no row-count limit, so there is no limit to report (P3, 2026-12-05) | Agreed |
| B-06 | Fix in Native: empty results use one message in two forms ("No <items>" / "There's nothing here yet."; "No Matching <items>" / "Nothing matches the current filters. Try Clear Filters.") in every table (P3, 2026-12-05) | Agreed |
| B-07 | Fix in Native: Refresh only in the toolbar (⌘R), a spinner while loading, the status bar shows the view's last-refreshed time, and the views' own Refresh buttons (Peers, Trackers, and others) go; the toolbar auto-refresh interval stays (P3, 2026-12-05) | Agreed |
| B-08 | Fix in Native: every table keeps its filters, columns, sort, page, selection, and open overlay when the operator leaves and returns, and filters, columns, and sort across restarts (P3, 2026-12-05) | Agreed |
| B-09 | Fix in Native: labels above the fields; Search · Clear Filters · Reset Filters right after the last field, in that order, on every view; Delete Orphaned stays in the Logs view, as well as in Service Settings → Cleanup (operator: handy in Logs) (P3, 2026-12-05) | Agreed |
| B-10 | Fix in Native: column widths belong to the operator; minimum 16 pt, no maximum, nothing resizes columns on its own (TVMaze slice 15c) (P3, 2026-12-05) | Agreed |
| R-02 | Fix in Native: one shared table toolbar and filter-bar set used by every table, so B-07–B-10 are fixed once (baseline D-03) (P3, 2026-12-05) | Agreed |
| R-03 | Large files are split by screen only when a slice works in them (baseline R-09) (P3, 2026-12-05) | Agreed |
| B-15 | Fix in Native: overlay title is the item's name with a grey subtitle of record type and state joined by " · " (Torrents "Torrent · Downloading", History "History · Removed"); Logs entries show "Log Entry" with level and category, and the event code becomes a field (P3, 2026-12-05) | Agreed |
| B-18 | Fix in Native: hover notes inside overlays use a small popover, as TVMaze NUI-066 (P3, 2026-12-05) | Agreed |
| B-04, B-16, B-17, B-19 | Fix in Native: merged into TUI-016 (B-04, B-16) and TUI-024 (B-17, B-19) (P3, 2026-12-05) | Agreed |
| A-01 | Fix in Service: the Service offers the allowed-value lists (torrent states, log levels, History outcomes, Service Settings choices) in one call; Native loads them once per connection (as TVMaze slice 8); WebUI2 keeps its copies until its later gap analysis (D-08) (P3, 2026-12-05) | Agreed |
| A-02 | Fix in Service: each action flag comes with the reason when the action is unavailable, and Reset Metadata Session gets its own flag; Native shows the reason as the greyed button's hover note (completes B-04, TUI-016) (P3, 2026-12-05) | Agreed |
| A-03 | Fix in Service: the Service sends the operator wording with each code (Processing Paused VPN reasons, Dashboard VPN status fallbacks, completion-callback states); Native shows it; texts shown to the operator in the slice for agreement (P3, 2026-12-05) | Agreed |
| A-04 | Keep as is: the Add Magnet format check is an operator aid; the Service still checks every link (`ParseMagnet`), as TVMaze kept A-08 (P3, 2026-12-05) | Agreed |
| B-25 | Fix in Native: one message pattern in the upper right for every operator action: green completed, orange partly completed, red failed; green and orange close after 6 seconds, red stays until closed; failures show the Service's own reason; replaces failure alerts and inline success text (P3, 2026-12-05) | Agreed |
| B-02, B-03, B-22, B-23 | Merged into TUI-045, TUI-002, TUI-035, and TUI-003 (P3, 2026-12-05) | Agreed |
| B-01, B-24 | Merged into TUI-007 and TUI-011 (P3, 2026-12-05) | Agreed |

Not Pursued:

- P2-3 C-16 (History opens with From and Through set to today): as designed. Each view has its own default filters, and Reset Filters restores them.
- TUI-018 and TUI-039 (no "…" on buttons that ask first): TorrentCore buttons do not use "…". TVMaze's own confirming buttons have none either; its Acquired overlay "Delete…" and "Delete with Data…" are the exception, to be fixed in TVMaze.

## P4 Fix Slices

Each slice: the operator agrees its scope and says when to start; it is built, deployed, and verified in Production
before the next (D-06). Versions and builds are the operator's decision per slice. Large files (R-03) are split only
when a slice works in them. Slice plan agreed in P3 batch 7 (operator, 2026-12-05).

| # | Slice | Contents | Touches | Status |
| --- | --- | --- | --- | --- |
| 1 | Service start-up and priority | D-10: `ProcessType` `Standard`; start each service once; launchers hold early stop signals; port-owner check in DMG apply and verify and in `install-launch-agents.zsh` | Deployment scripts, launchers, LaunchAgent templates; Test (flat), Dick, Tom | Deployed: Test (flat) and Dick (Shared DMG `startup-and-priority`); priority 20 confirmed on both |
| 2 | Colours | TUI-007 (with B-01, TUI-006): `TorrentCoreMacTheme` with the baseline roles (accent, warning, error, success, Production, Test, content background `#FBF9F6` light / system dark); app-wide orange accent replacing the three filter-bar tints; every literal colour (about 40 in 10 files) uses a role; no row stripes in the five tables, thin separators, warm background behind tables, forms, and lists; overlay buttons follow the accent; a source test refuses literal colours in views. In-progress states (Connecting, Restarting) use grey (secondary), not blue; Unclassified connections stay grey | Native | Built (2026-12-05, source and build): package tests 41 passed; Mac app and tests compiled; unit tests not executed (their host app loads the saved Production connection); colour-test logic run standalone. Verified (2026-12-05): operator ran Native `1.2.0` build `19` from Xcode (`8306df4`) against Production, light and dark; no DMG built |
| 3 | Text size | TUI-045, as the baseline Text Size section: five sizes (Smaller 90 %, Standard 100 %, Large 115 %, Larger 130 %, Largest 150 %); Settings → Appearance Text Size picker below Appearance, saved per Mac at once like Appearance, with the note "Text Size applies to all TorrentCore text on this Mac. View → Make Text Bigger (⌘+) and Make Text Smaller (⌘−) change it too."; View → Make Text Bigger (⌘+), Make Text Smaller (⌘−), Actual Size (no shortcut, as TVMaze), each disabled at its limit and saved at once; all 62 font uses through one shared text style (exactly the macOS style at Standard), including the help icon and the processing-paused icon; column titles in the five tables (11 pt at Standard); buttons, pickers, and fields in the macOS control sizes, small progress spinners stay small; column and fixed field widths unchanged; menus, window title, and alerts not covered; Dashboard card sizes stay in slice 11. Size steps in TorrentCoreKit with package tests; the stored choice in the Mac app beside Appearance; a source test refuses fixed fonts and sizes in views. Native `1.3.0` build `20` | Native | Built (2026-12-05, source and build): package tests 42 passed; Mac app and tests compiled; Mac unit tests not executed (their host app loads the saved Production connection); fixed-font test logic run standalone. Verified (2026-12-05): operator ran Native `1.3.0` build `20` from Xcode (`b3d4dd7`) against Production at all five sizes; no DMG built |
| 4 | Values | TUI-001 (B-12): the shared timestamp formatter shows local `yyyy-MM-dd HH:mm:ss` everywhere it is used (tables, overlays, Dashboard, Connection "Last attempted"); date filters stay in slice 6. B-14: Trackers Since Announce and Since Scrape show `HH:mm:ss`, hours counting on past 24 (`26:05:12`); "Never" stays (Service fix in slice 7); exports write local `yyyy-MM-dd HH:mm:ss` instead of UTC ISO. TUI-013 (with TUI-026, TUI-020 units): sizes and rates never show a bytes unit (smallest unit KB, 1 KB = 1,000 bytes as now); a size or rate that is zero or under 0.5 KB shows `—` (operator: no `0 KB`, no `0 KB/s`). B-20: every missing value `--` becomes `—`, including Peers `N/A` for an unknown yes/no; the `--` clean-up in export file names is not a missing value and stays. TUI-004 (with TUI-027): History State, Outcome, Removal Kind, Removal Reason (`automatic_cleanup`, `manual_remove`, `manual_remove_delete_data`, `executable_payload_rejected`, `media_payload_rejected`), and Wait Reason show as words in the list and overlay, display only; an unknown code is split into words; exports keep the stored codes. TUI-031: log categories show capitalised in the Category menu, column, and overlay, with `vpn` as `VPN`; the filter still sends the stored key; event types and exports keep the codes. TUI-040: engine rate limits entered and shown in KB/s, saved as bytes per second; labels "Maximum download KB/second (0 = unlimited)" and "Maximum upload KB/second (0 = unlimited)"; help text unchanged; a saved limit that is not whole KB shows rounded and becomes whole KB only when that field is changed and saved. Package tests for the formatters; a source test refuses `"--"` placeholders and byte formatting outside the shared formatter. Native `1.4.0` build `21` | Native; TorrentCoreKit | Built (2026-12-05, source and build): package tests 45 passed; Mac app and tests compiled; Mac unit tests not executed (their host app loads the saved Production connection); value-check test logic run standalone. Verified (2026-12-05): operator ran Native `1.4.0` build `21` from Xcode (working tree before commit, with the History filter-menu and Pause/Resume fixes) against Production; no DMG built |
| 5 | Shared table pieces | Toolbar (from slice 4 testing): the main toolbar becomes a plain, non-customisable toolbar, as TVMaze's is, which removes the AppKit `autosavesConfiguration` error at its cause (AppKit saves and checks only customisable toolbars); table views keep adding their own Sort, Columns, and Export, built from the shared pieces (operator, option 2; replaces moving them into the main toolbar). R-02: one shared Sort button, Columns menu, Export menu, and Rows/page bar used by all five tables; Peers and Trackers keep them in their sheet header; the shared filter bar comes with B-09 in slice 6. B-05, R-01: Rows 25, 50, 100, 250, 1000, 5000 in all five tables, defined once in TorrentCoreKit; each table keeps its default; Logs Recent stays until slice 6. B-06: "No <items>" / "There's nothing here yet." and "No Matching <items>" / "Nothing matches the current filters. Try Clear Filters." with items Torrents, History Records, Log Entries, Peers, Trackers; Peers and Trackers (no filters) use the first form; Torrents gets a Clear Filters button now. B-07: toolbar Refresh (⌘R) turns into a spinner while the open view loads; unavailable without a connection and while Service Settings has unsaved edits; the status bar shows "Last refreshed" and the open view's time at its right end, after the connection state; own Refresh buttons go (Dashboard empty state, Torrents unavailable state, Processing Paused banner, Peers, Trackers); ⌘R refreshes the Peers and Trackers sheets, with no button; the auto-refresh menu stays. B-10: every column minimum 16 pt, no maximum, designed widths unchanged; nothing resizes columns on its own (window, sidebar, text size, new data), using TVMaze's `TVMazeMacTableColumnSizing` approach (a runtime hook on the macOS table's column autoresizing); unused column-measuring code removed. TUI-014: every table cell shows one line (Torrents Name, History Name and Removal Reason, Logs Event and Message, Trackers Failure and Warning); overlays show the full value (D-28). A source test refuses Refresh buttons in views other than the main toolbar, a customisable main toolbar, and column minimums other than 16 pt. Native `1.5.0` build `22` | Native; TorrentCoreKit | Built (2026-12-05, source and build): package tests 46 passed; Mac app and tests compiled; Mac unit tests not executed (their host app loads the saved Production connection); source-test logic run standalone. Verified (2026-12-06): operator ran Native `1.5.0` build `22` from Xcode (working tree before commit) against Production; no DMG built |
| 6 | Filters and date ranges | B-09: labels above the fields on every filter bar (History changes; Logs already has them); one shared Search · Clear Filters · Reset Filters right after the last field, as TVMaze's `TVMazeMacFilterButtons`; Torrents stops filtering as you type: its search text, State, Category, and Reason apply on Search, and the Logs "Search loaded logs" text applies on Search too, so every TorrentCore table works like History and every TVMaze table (operator); Logs keeps Delete Orphaned at the end of its filter bar, after Reset Filters, set apart by a gap. B-13, TUI-001: one shared date-time filter per bound on History and Logs, as TVMaze's `TVMazeMacDateTimeFilter`: a button showing `yyyy-MM-dd HH:mm:ss`, a calendar with a time field to the second, Today, Clear, and Done; "Any" when no date is set (replaces the checkboxes); defaults From today `00:00:00`, To today `23:59:59`, shown grey. History in the Service: `FromUtc` and `ToUtc` added to the History query, applied to `LastUpdatedAtUtc`; `FromDate` and `ToDate` stay for WebUI2 (D-08); `openapi.json` regenerated and the Kit mapping updated. TUI-030: History drops `take: 500` (the Service already returns all rows without Take); Logs `take=0` returns all rows, an omitted `take` still returns 100; Logs drops Recent and its "most recent" notice and loads today by default; with no limit left, the NUI-064 notice has nothing to show and is not added. TUI-025: Show Abandoned sets Outcome to Abandoned, From and To to Any, and searches; the abandoned count loses its 500 limit. B-08: on leave and return, the page and search text are kept on Torrents, History, and Logs, and the Service Settings group is kept; across restarts, History and Logs filters and the Torrents search text are saved, dates and times as entered, with today used only when nothing is saved and by Reset Filters (as TVMaze). Versions: Native `1.6.0` build `23`, Service `1.2.0` build `19`; WebUI2 unchanged | Native; Service and Kit for the History and Logs queries | Built (2026-12-06, source and build): 479 Service, 33 WebUI2, 47 package, and 62 script tests passed; Mac app and tests compiled; Mac unit tests not executed (their host app loads the saved Production connection); new logic and the source scan run standalone. Committed `21aeeec`; Service `1.2.0` build `19` deployed to Test (flat Intel deploy). Verified (2026-12-06): operator ran Native `1.6.0` build `23` from Xcode against Test, including the shown-column fix found in testing; Deployed (2026-12-06): Shared DMG `TorrentCore.2026.12.06.shared.filters-and-date-ranges` installed on Dick Production (CA-Desktop); `api/host/status` reports Service `1.2.0`, build `ea863df` |
| 7 | Service data fixes | TUI-019: Peers Endpoint sent as `address:port` (IPv6 in brackets) instead of the engine's URI text. TUI-021: when the engine's value means never, Since Announce and Since Scrape are sent with no value (Native shows "Never", WebUI2 `--`; already an optional field, so no API change). TUI-022: new tracker field `Address`, the tracker URI's host and port only (the port left out when it is the scheme's default; path and query, which can hold a passkey, never sent); Kit tracker model gains it; Native Trackers gets an "Address" column, shown by default, right after Tracker; Tier and Tracker unchanged. TUI-032: the connection activity summary sets the log's Torrent ID; new entries only, existing rows keep `--`. The three conversions become small Service helpers with unit tests (IPv4, IPv6, never, an address with a passkey), plus a test that the summary log carries the Torrent ID, a Kit decoding test, and a regenerated `openapi.json`. WebUI2 has no code change (ignores `Address`; its `--` against Native's "Never" goes to the later gap analysis, D-08) but is rebuilt with the shared Contracts. TorrentCoreMobile not built or tested. Versions: Service `1.3.0` build `20`, Native `1.7.0` build `24`, WebUI2 `1.0.0` build `20` when in a DMG. Route: commit, deploy to Test, operator tests Native from Xcode against Test, then the Production DMG | Service, Contracts, Kit, Native; WebUI2 rebuilt only | Built (2026-12-06, source and build): 490 Service, 33 WebUI2, 48 package, and 62 script tests passed; Mac app and tests compiled; Mac unit tests not executed (their host app loads the saved Production connection). Committed `572c131`; Service `1.3.0` build `20` deployed to Test (flat Intel deploy). Verified (2026-12-06): operator ran Native `1.7.0` build `24` from Xcode against Test with active torrents; Deployed (2026-12-06): Shared DMG `TorrentCore.2026.12.06.shared.service-data-fixes` installed on Dick Production (CA-Desktop), reported deployed and working by the operator |
| 8 | Service lists, reasons, and wording | A-01 allowed values; A-02 action reasons; A-03 operator wording (texts agreed first) | Service and Native; WebUI2 checked | Planned |
| 9 | Overlays | TUI-024 field row; TUI-015 groups (names agreed first); TUI-016 Related Data, Actions, Remove; TUI-034 links; TUI-033 Details; B-15 titles; B-18 hover notes | Native (uses slice 8 reasons) | Planned |
| 10 | Settings, Connection, Add Magnet, messages | TUI-002 checkboxes; TUI-003, TUI-041, TUI-042 Connection (wording agreed first); TUI-043 with TUI-044 Settings destination; TUI-035 and TUI-046 sidebars; TUI-023 Add Magnet; B-25 messages | Native | Planned |
| 11 | Dashboard | TUI-011 layout (mock agreed first); TUI-009 cards opening filtered views; TUI-008 feed removed, Logs card added | Native | Planned |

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
| 2026-12-04 | Operator started P2 and approved procedure D-11. Sitting plan recorded; waiting for the About screenshot and the Dashboard screenshots. |
| 2026-12-04 | P2 sitting 0: installed Native is `1.1.0` (18), matching the branch. Sitting 1 (Dashboard) screenshots received at full width and small window, with a TVMaze Dashboard reference. Operator findings TUI-007 (black and white, not like TVMaze) and TUI-008 (rolling events at the bottom). Claude comments C-01–C-05 await keep/drop. |
| 2026-12-04 | Sitting 1: operator kept C-01–C-05, recorded as TUI-009–TUI-013. Sitting 1 done. |
| 2026-12-04 | P2 sitting 2 (Torrents): empty state, list, and overlay screenshots received, with TVMaze Acquired list and overlay references. Claude comments C-06–C-10 await keep/drop. Peers, Trackers, and Add Magnet sheets still to come. |
| 2026-12-04 | Sitting 2: Peers, Trackers, and Add Magnet screenshots received, with the TVMaze Add Magnet reference. Claude comments C-11–C-15 added; C-06–C-15 await keep/drop. |
| 2026-12-04 | Sitting 2: operator kept C-06–C-15, recorded as TUI-014–TUI-023. TUI-021 and TUI-022 need Service and API changes, which bring WebUI2 into scope under D-08. Sitting 2 done. |
| 2026-12-04 | Operator note on TUI-013: a zero transfer rate should probably show as `--`. |
| 2026-12-04 | P2 sitting 3 (History): list, overlays for an active and a removed record, and the Show Abandoned result received. Claude comments C-16–C-21 await keep/drop. |
| 2026-12-04 | Sitting 3: C-16 not pursued (default filters as designed; Reset Filters restores them). Operator finding TUI-024: overlays do not left-align field names as TVMaze does. C-17 under discussion: the abandoned count is loaded for all dates, while Show Abandoned keeps the current date range. C-18–C-21 await keep/drop. |
| 2026-12-04 | Sitting 3: operator kept C-17, reworded to the count/date-range mismatch, as TUI-025. |
| 2026-12-04 | Sitting 3: operator kept C-18–C-21 as TUI-026–TUI-029. Sitting 3 done. |
| 2026-12-04 | P2 sitting 4 (Logs): list, filter menus, and an overlay received. Claude comments C-22–C-25 await keep/drop. |
| 2026-12-04 | Sitting 4: operator kept C-22–C-25 as TUI-030–TUI-033 and added TUI-034 (TVMaze links between views, set to the related rows). Sitting 4 done. |
| 2026-12-04 | P2 sitting 5 (Service Settings): all nine groups received, with the TVMaze Controls reference. Operator finding TUI-035 (section sidebar not resizable). Claude comments C-26–C-30 await keep/drop. |
| 2026-12-04 | Sitting 5: operator kept C-26–C-30 as TUI-036–TUI-040. Sitting 5 done. |
| 2026-12-04 | TVMaze Cleanup reference received: its Delete buttons ask first and have no "…". Operator questions the "…" findings (TUI-018, TUI-039); the TVMaze Acquired overlay from sitting 2 does show "Delete…" and "Delete with Data…". Decision pending. |
| 2026-12-04 | Operator: no "…" on TorrentCore buttons. TUI-018 and TUI-039 not pursued. The Acquired overlay "Delete…" and "Delete with Data…" are a TVMaze fix. |
| 2026-12-04 | P2 sitting 6 (Connection and App Settings): screenshots and TVMaze references received. Claude comments C-31–C-34 await keep/drop. |
| 2026-12-04 | Sitting 6: operator kept C-31–C-34 as TUI-041–TUI-044. Sitting 6 done; P2 done. Next: P3 dispositions, one finding at a time. |
| 2026-12-05 | P3 started. Operator approved procedure D-12 and the batch order. Batch 1 (values and wording) proposed. |
| 2026-12-05 | Batch 1 agreed: TUI-001, TUI-004 (with TUI-027), TUI-013 (with TUI-026 and TUI-020 units), TUI-020 encryption kept, TUI-031, TUI-040; TUI-012 decided later with TUI-008. Zero rate shows `—` (operator). Operator asked where text size falls (B-02, not yet a finding). |
| 2026-12-05 | Operator agreed: B-02 becomes TUI-045 (batch 5); P1 candidates with no finding are decided in their batches (D-12 amended). |
| 2026-12-05 | Batch 2 agreed: TUI-014, TUI-025, TUI-030 (with B-05, R-01), TUI-038, B-06, B-07, B-08, B-09, B-10, R-02; B-11 superseded. Operator: History and Logs default to date ranges with time and no row-count limit. Delete Orphaned stays in the Logs view too (operator). |
| 2026-12-05 | Batch 3 agreed: TUI-024 (with TUI-005, TUI-017, TUI-028, B-19, B-17), TUI-015 (with TUI-029), TUI-016 (with B-16, B-04), TUI-034 overlay part (Dashboard part to batch 6), TUI-033, B-15, B-18. |
| 2026-12-05 | Batch 4 agreed: TUI-019, TUI-021, TUI-022 (host and port only), TUI-032, A-01, A-02, A-03 as Fix in Service; A-04 kept. |
| 2026-12-05 | Batch 5 agreed: TUI-002, TUI-003, TUI-023 (Category starts on TV, operator), TUI-035, TUI-041, TUI-042, TUI-043 (with TUI-044), TUI-045, B-25; TUI-036 and TUI-037 kept as is (TVMaze is the same). |
| 2026-12-05 | Batch 6 agreed: TUI-007 (with B-01, TUI-006), TUI-009, TUI-011 (with TUI-010, B-24), TUI-008 (feed removed, Logs card added), TUI-012 closed with it, TUI-034 Dashboard part. All findings now have a disposition. Next: batch 7, P4 slices. |
| 2026-12-05 | Batch 7 agreed: P4 slices 2–11 (Colours, Text size, Values, Shared table pieces, Filters and date ranges, Service data fixes, Service lists and reasons, Overlays, Settings and Connection, Dashboard). P3 done. Next: agree slice 2 scope. |
| 2026-12-05 | Slice 2 (Colours) scope agreed as proposed, including grey for in-progress states and grey for Unclassified connections. |
| 2026-12-05 | Slice 2 built: `TorrentCoreMacTheme` and `torrentCoreContentBackground()` in `TorrentCoreMacComponents.swift`; app-wide accent tint on the main window and Settings; filter-bar tints removed; every literal colour in 10 Native files uses a role; no row stripes and the warm light background on the main content, Peers and Trackers sheets, and Settings; source test `nativeViewsUseThemeRolesInsteadOfLiteralColours`. Evidence: source and build only. |
| 2026-12-05 | Slice 2 release identity: Native `1.2.0` build `19` (operator; the patch digit is for bug fixes only), shipped in the separate Native app DMG because only the Native app changed. Service and WebUI2 unchanged. |
| 2026-12-05 | Slice 2 verified by the operator from an Xcode run of `8306df4` against Production, light and dark; no DMG (operator). Unclassified grey shows only with no connection or a profile saved before environments existed: Save requires Production or Test. Nothing to change. |
| 2026-12-05 | Slice 3 (Text size) scope agreed as proposed, including no Actual Size shortcut, the Settings note wording, and Native `1.3.0` build `20`. |
| 2026-12-05 | Slice 3 built: `TorrentCoreTextSize` (TorrentCoreKit); `TorrentCoreMacText`, `torrentCoreFont`, and `torrentCoreTextSize` in `TorrentCoreMacComponents.swift`, applied at the main window and Settings roots; View menu Make Text Bigger (⌘+), Make Text Smaller (⌘−), Actual Size; Settings → Appearance Text Size picker and note (Settings window 440 → 500 pt tall so it fits); all 62 font uses and all 80 column titles in the five tables follow the setting; column measurement stays at Standard; source test `nativeViewsUseSharedTextStylesInsteadOfFixedFonts`. Evidence: source and build only. TorrentCoreMobile not built: the phone app will be made obsolete and is out of all coding, testing, and building (operator). |
| 2026-12-05 | Slice 3 verified by the operator from an Xcode run of `b3d4dd7` against Production at all five sizes; no DMG. Nothing to change. |
| 2026-12-05 | Slice 4 (Values) scope agreed. Operator changes to the proposal: a zero size shows `—`, not `0 KB` (replaces that part of the TUI-013 disposition), and a size or rate under 0.5 KB shows `—`. Approved: long durations count on in hours, exports use local dates and keep stored codes, `VPN`, Peers `N/A` becomes `—`, the rate-limit labels, Native `1.4.0` build `21`. |
| 2026-12-05 | Slice 4 built: `TorrentCoreDisplayFormatter` in TorrentCoreKit gains `missing` (`—`), KB-only `bytes` and `rate` with `—` under 0.5 KB, local `timestamp` and `timestampText`, `duration(seconds:)`, and `codeWords`; every Native `--` and Peers `N/A` uses `missing`; History State, Outcome, Removal Kind, Removal Reason, and Wait Reason and Log categories show as words; Trackers durations use `HH:mm:ss`; exports write local timestamps and keep stored codes; engine rate limits in KB/s, written only when the field is changed (the agreed note said when the section is saved; corrected to match). Source test `nativeViewsUseSharedValueFormattersInsteadOfOwnPlaceholdersAndUnits`. Evidence: source and build only. |
| 2026-12-05 | Slice 4 test, operator finding: the History Category menu shows "All Categori…" at Standard and larger. Cause: the four History filter menus (Category, State, Outcome, Rejection reason) had fixed widths (180–235 pt) holding both label and value; present before UI-001. Fixed in slice 4 (operator): they size to their content. The Logs To filter was checked too: it works; the value entered was PM (AM/PM goes in slice 6). |
| 2026-12-05 | Slice 4 test, operator finding: Xcode console messages. AppKit's `autosavesConfiguration … TorrentCore.MainToolbar.v7` error came from Pause and Resume being added to and removed from the customisable main toolbar on entering and leaving Torrents (present before UI-001). Pause and Resume changed in slice 4 (operator): both stay in the toolbar and are hidden outside Torrents, as the inspector button is. The error remained: the operator saw it only on switching from Logs to Dashboard, which fits the Sort, Columns, and Export buttons that Torrents, History, and Logs add to the toolbar and Dashboard does not (cause read from code, not proven). Fix moved to slice 5 (operator); the Pause and Resume change stays. Not ours: `Connection refused` on `::1.7033` (the Service listens on IPv4 only; `localhost` tries IPv6 first, then connects over IPv4) and the drawing-system, glass-window, and debugger messages. |
| 2026-12-05 | Slice 4 verified by the operator from an Xcode run against Production; no DMG. Nothing else to change. Next: agree slice 5 (Shared table pieces) scope. |
| 2026-12-05 | Slice 5 (Shared table pieces) scope agreed as proposed: ⌘R without a button in Peers and Trackers, Clear Filters added to Torrents now, one line in every table cell, TVMaze's column-sizing hook, "Last refreshed" at the right of the status bar, the empty-result item names, and Native `1.5.0` build `22`. |
| 2026-12-05 | Slice 5 toolbar approach changed before coding (operator, option 2): TVMaze's main toolbar is plain and its table views add their own items, so it never gets the error; TorrentCore's main toolbar becomes plain too, instead of hosting the table menus. Toolbar customisation (reordering Add Magnet and Refresh) goes. |
| 2026-12-05 | Slice 5 built: main toolbar plain (no identifier, no reordering); `TorrentCoreMacSortButton`, `TorrentCoreMacColumnsMenu`, `TorrentCoreMacExportMenu`, and `TorrentCoreMacEmptyResults` in `TorrentCoreMacTableSupport.swift`, used by Torrents, History, Logs, Peers, and Trackers; Rows from `TorrentCoreTablePageSize` in TorrentCoreKit (renamed from `TorrentCoreTorrentPageSize`, which only the Mac app used), 25 to 5000; toolbar Refresh spinner from the open view's load state and "Last refreshed" in the status bar (Dashboard, Torrents, History, Logs, Service Settings; Connection has no load time of its own); Refresh off while Service Settings has unsaved edits; own Refresh buttons removed (Dashboard and Torrents empty states, Processing Paused, Peers, Trackers) and `TorrentCoreMacRefreshShortcut` gives the sheets ⌘R; the Torrents empty state loses its Add Magnet button (the toolbar keeps it); History and Logs show "No Matching" whenever a filter (or Logs search) is applied, History's default date range included; Torrents Clear Filters added; every table cell one line; `TorrentCoreMacTableColumnSizing` (TVMaze's autoresizing hook only, not its column-order hook) installed at app start; every column minimum 16 pt; unused column measuring removed. Evidence: source and build only. |
| 2026-12-06 | Slice 5 verified by the operator from an Xcode run against Production; no DMG. The AppKit `autosavesConfiguration` toolbar error no longer appears. SwiftUI logged a burst of twelve `Cycle detected through attribute` lines once, on the first run, and not again in later testing; cause unknown, watched for, no code change. Next: agree slice 6 (Filters and date ranges) scope. |
| 2026-12-06 | Slice 6 (Filters and date ranges) scope agreed. Changed from the proposal (operator): Torrents stops filtering as you type and applies its filters on Search, like History and every TVMaze table (the list reloads every refresh period and is rarely more than one page, so Search needs nothing more); dates and times are saved as TVMaze saves them (read from `TVMazeMacApplicationLogsView.swift` and `TVMazeMacOperationLogsView.swift`: From and To dates and times kept as entered, today only when nothing is saved). Agreed as proposed: Service `FromUtc`/`ToUtc` for History, Logs `take=0` for all rows, Delete Orphaned after Reset Filters, Native `1.6.0` build `23`, Service `1.2.0` build `19`. The Logs "Search loaded logs" text, which also filtered as you type (`TorrentCoreMacLogsView.swift:270`), applies on Search too (operator). |
| 2026-12-06 | Slice 6 built. Service: `FromUtc`/`ToUtc` on the History query (`LastUpdatedAtUtc`, inclusive), Logs `take=0` returns every row (a missing `take` still returns 100); `openapi.json` regenerated; Kit `TorrentCoreHistoryQuery.fromUTC`/`toUTC` and `TorrentCoreLogQuery.allRows`; the abandoned count has no limit. Native: `TorrentCoreMacFilterButtons`, `TorrentCoreMacDateTimeFilter` (with an AppKit seconds field, as TVMaze), and `TorrentCoreMacFilterField` (label above) in `TorrentCoreMacTableSupport.swift`; Torrents, History, and Logs filter only on Search; History and Logs load by date range with no row limit (Recent and its notice gone); Show Abandoned sets Outcome Abandoned and From and Through to Any. Applied filters and each table's page are held by the shell, so they survive leaving and returning; filters are saved as JSON under `TorrentCore.Mac.Torrents/History/Logs.Filters.v1` (dates and times as entered; Torrents reads the earlier State, Category, and Reason keys once); a saved value that cannot be read gives the default filters, as TVMaze does. Service Settings keeps its open group on leave and return. History From/Through help text says "date and time". Versions: Native `1.6.0` build `23`, Service `1.2.0` build `19`. Checks: .NET build clean apart from the existing NU1903 warnings; 479 Service and 33 WebUI2 tests pass (temporary storage roots); 47 package tests pass; 62 script tests pass; Mac app and test targets build (Mac unit tests are compiled, not run: their host app loads the saved Production connection); the new date-bound and saved-filter logic and the source scan were run as standalone scripts on the real sources (and the scan on a planted copy, which it caught). |
| 2026-12-06 | Slice 6 committed as `21aeeec` (operator approved) and deployed to Test (CA-Server, flat Intel deploy from the branch worktree); `api/host/status` reports Service `1.2.0`, build `21aeeec`. Operator testing from Xcode against Test, first findings: (1) a column shown from the Columns menu appeared in the middle, not at the end. Cause: slice 5 copied TVMaze's column-sizing hook without its `NSTableColumn.isHidden` exchange, which moves a shown column to the end (baseline Tables). Fixed in slice 6 (operator approved): `TorrentCoreMacTableColumnSizing` adds that exchange, as TVMaze. (2) The main sidebar cannot be resized: new finding TUI-046, for slice 10 with TUI-035 (operator). Everything else the operator could test looks OK. |
| 2026-12-06 | Slice 6 verified by the operator from an Xcode run against Test: a shown column now goes to the end; everything else looks OK. Production still runs Service `1.1.0`: Native `1.6.0` there shows one log row and ignores the History date range until Service `1.2.0` is deployed (DMG). Next: agree slice 7 (Service data fixes) scope. |
| 2026-12-06 | Production DMG decisions (operator): WebUI2 `1.0.0` build `19` (its bundle changes with the shared Contracts library; same version, as in slice 1); fast-forward `main` to the branch tip and build from the main checkout, nothing pushed; one Shared DMG `TorrentCore.2026.12.06.shared.filters-and-date-ranges` with `release-service-app-dmg.zsh` (Service `1.2.0` build `19`, WebUI2 `1.0.0` build `19`, Native `1.6.0` build `23`), installed on CA-Desktop with the guided installer. |
| 2026-12-06 | Operator built the Shared DMG `TorrentCore.2026.12.06.shared.filters-and-date-ranges` from the main checkout (`main` fast-forwarded to `ea863df`, operator approved; not pushed) and installed it on Dick Production (CA-Desktop). `api/host/status`: Service `1.2.0`, build `ea863df`, status Ready, VPN Ready. Builder, guided-installer, and verify output, the DMG checksum, and the Native `1.6.0` drag and Dashboard check were not reported. Next: agree slice 7 (Service data fixes) scope. |
| 2026-12-06 | Slice 7 (Service data fixes) scope agreed as proposed (operator): one `Address` field (host and port, default port left out), a Native "Address" column after Tracker, no WebUI2 code change, no backfill of older summary log rows, Service `1.3.0` build `20`, Native `1.7.0` build `24`, WebUI2 `1.0.0` build `20` when in a DMG, Test first. TorrentCoreMobile is not built (operator); the mobile build command is removed from `clients/apple/README.md` (operator). Next: start slice 7 on the operator's word. |
| 2026-12-06 | Slice 7 built. Service: `MonoTorrentEngineAdapter` gains `FormatPeerEndpoint` (Uri host and port), `FormatTrackerAddress` (`Uri.Authority`: host and port, the port left out when it is the scheme's default, no user information, path, or query), and `SecondsSinceOrNever` (`TimeSpan.MaxValue` → no value); the connection activity summary request is built by `CreateConnectionActivitySummaryLogRequest`, which sets `TorrentId`. `TorrentTrackerDto.Address` added; `openapi.json` regenerated. Kit: `TorrentCoreTracker.address`, mapped and in the preview fixtures. Native: Trackers "Address" column after Tracker, shown by default, sortable, first field in the export; Since Scrape moved into the column group (SwiftUI allows ten columns per group). Versions: Service `1.3.0` build `20`, Native `1.7.0` build `24`; WebUI2 unchanged until a DMG. Checks: .NET build clean apart from the existing NU1903 warnings; 490 Service tests (11 new) and 33 WebUI2 tests pass; 48 package tests pass; 62 script tests pass; Mac app and test targets build (Mac unit tests compiled, not run). Not yet seen against a live engine: the endpoint and address formats, "Never", and the summary Torrent ID; a saved Trackers column layout may place the new column elsewhere. |
| 2026-12-06 | Slice 7 committed as `572c131` (operator approved) and deployed to Test (CA-Server, flat Intel deploy from the branch worktree; operator ran `install-launch-agents.zsh all`); `api/host/status` reports Service `1.3.0`, build `572c131`, status Ready, VPN Ready, no torrents. Next: operator test of Native `1.7.0` build `24` from Xcode against Test. |
| 2026-12-06 | Slice 7 verified by the operator from an Xcode run against Test with active torrents: Peers Endpoint shows `address:port`; Trackers Address shows host and port after Tracker (a scheme's default port left out); Since Scrape shows "Never"; connection activity summary logs carry their Torrent ID with Show Torrent and Show History. Finding during the test: a Native build from before slice 7 could not open Trackers against Service `1.3.0` ("Additional properties are disabled, but found 1 unknown keys", `[0].address`): the generated Kit client refuses fields it does not know in shapes `openapi.json` marks strict. The slice 7 proposal (decision E) covered only an older Service with a newer Native. Service and Native ship together; recorded in [Deployment](../deployment.md). Since Announce and Since Scrape remain per tier, as the engine keeps them; not changed. Production still runs Service `1.2.0`. Next: agree slice 8 (Service lists, reasons, and wording) scope, or a slice 7 Production DMG. |
| 2026-12-06 | Slice 7 Production DMG decisions (operator): WebUI2 `1.0.0` build `20` (its bundle changes with the shared Contracts library; as agreed in the slice 7 scope); fast-forward `main` to the branch tip and build from the main checkout, nothing pushed; one Shared DMG `TorrentCore.2026.12.06.shared.service-data-fixes` with `release-service-app-dmg.zsh` (Service `1.3.0` build `20`, WebUI2 `1.0.0` build `20`, Native `1.7.0` build `24`, shipped together), installed on CA-Desktop with the guided installer. |
| 2026-12-06 | Operator built the Shared DMG `TorrentCore.2026.12.06.shared.service-data-fixes` from the main checkout (`main` fast-forwarded to `68d4b5a`, operator approved; not pushed) and installed it on Dick Production (CA-Desktop); operator reports it deployed and working. Not reported: the `api/host/status` output (expected Service `1.3.0`, build `68d4b5a`), builder, guided-installer, and verify output, the DMG checksum, and the Native `1.7.0` drag and Dashboard check. Next: agree slice 8 (Service lists, reasons, and wording) scope. |
