# UI Baseline Alignment (UI-001)

## Purpose And Status

Review TorrentCore Native against the
[Native UI Baseline](https://github.com/dkluis/TVMaze/blob/master/docs/native-ui-baseline.md) (accepted 2026-12-03,
TVMaze D-35), then fix the gaps in small slices. WebUI2 changes only when an API change needs it (D-08). The
process follows TVMaze UI-009 ([progress](https://github.com/dkluis/TVMaze/blob/master/docs/decisions/native-ui-baseline-progress.md),
[inventory](https://github.com/dkluis/TVMaze/blob/master/docs/decisions/native-ui-baseline-inventory.md),
[findings](https://github.com/dkluis/TVMaze/blob/master/docs/decisions/native-ui-baseline-findings.md)). Work-queue
item: [UI-001](../work-queue.md#user-interface).

Status: **P2 done** (2026-12-04): all six sittings walked on Production; findings TUI-007–TUI-044 recorded. Next: P3 dispositions. Branch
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

## Phases

| Phase | Activity | Output | Status |
| --- | --- | --- | --- |
| P1 | Inventory Native from source, screen by screen, against the baseline | [P1 Inventory](#p1-inventory) | Done (2026-12-04): operator review done |
| P2 | Walkthrough using the operator's Production screenshots | [P2 Walkthrough](#p2-walkthrough) | Done (2026-12-04): six sittings, TUI-007–TUI-044 |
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
| TUI-001 | S10 | Dates and times are US style with AM/PM (`11/22/2026 6:24 AM`). | Dates and Times | B-12 | | Proposed |
| TUI-002 | S11 | "Delete logs for completed torrents" is a switch, not a checkbox. | Controls | B-03 | | Proposed |
| TUI-003 | S12 | Connection shows "Service Address" twice. | Layout | B-23 | | Proposed |
| TUI-004 | S16 | History's Removal Reason shows the raw code `automatic_cleanup`. | Overlays and Fields | B-21 | | Proposed |
| TUI-005 | S22 | Overlay fields don't line up: Info Hash sits out of line, and the Torrent ID label appears below its value. | Overlays and Fields | B-19 | | Proposed |
| TUI-006 | S23 | The Torrents overlay uses a different colour scheme (plain grey buttons where TVMaze uses the orange accent). | Colours | B-01 | | Proposed |
| TUI-007 | P2-1 | Operator: the Dashboard does not look or feel like the TVMaze Dashboard; it is only black and white (TVMaze Dashboard screenshot as reference). | Dashboard, Colours | B-01, B-24 | | Proposed |
| TUI-008 | P2-1 | Operator: the Dashboard has rolling data at the bottom (Recent Lifecycle Events, up to 12 entries, refreshed while visible); the TVMaze Dashboard has no event feed. | Dashboard | B-24 | | Proposed |
| TUI-009 | P2-1 C-01 | Metric cards have a small grey title and a white value on a grey box; no orange label or subtitle line as on the TVMaze cards. | Dashboard, Colours | B-01, B-24 | | Proposed |
| TUI-010 | P2-1 C-02 | "Current Transfer" is a large bold heading outside a box; the other Dashboard groups use small group-box titles. | Dashboard, Layout | B-24 | | Proposed |
| TUI-011 | P2-1 C-03 | At full width, Service, VPN Connection, and Capacity & Startup Recovery stay narrow on the left while Torrent States and the events span the window; cards stop at 260 pt and leave most of the row empty. | Dashboard, Layout | B-24 | | Proposed |
| TUI-012 | P2-1 C-04 | Lifecycle events show raw type codes as titles (`torrent.logs.orphaned_deleted`) with a lowercase category under them. | Overlays and Fields | B-21, A-03 | | Proposed |
| TUI-013 | P2-1 C-05 | A zero transfer rate shows as "Zero KB/s", not `0 KB/s`. Operator note (2026-12-04): a zero rate should probably show as `--`. | Overlays and Fields | | | Proposed |
| TUI-014 | P2-2 C-06 | The Torrents Name column wraps to two lines, so rows with long names are twice as tall. | Tables | B-10 | | Proposed |
| TUI-015 | P2-2 C-07 | The Torrents overlay lists about 26 fields in one run with no group headings; TVMaze groups them (Torrent, TorrentCore). | Overlays and Fields | B-16, B-19 | | Proposed |
| TUI-016 | P2-2 C-08 | Pause/Resume, Peers/Trackers, and History/Logs are text-only button pairs above the fields; TVMaze has one Actions group with icons after the fields. | Overlays and Fields | B-04, B-16 | | Proposed |
| TUI-017 | P2-2 C-09 | Torrent ID's Copy button is stacked under the value, so the row is two lines tall and the label lines up with neither. | Overlays and Fields | B-17, B-19, TUI-005 | | Proposed |
| TUI-018 | P2-2 C-10 | Remove from TorrentCore, Remove & Delete Data, Reset Metadata Session, and Retry Completion Callback ask first but do not end in "…" (TVMaze: "Delete…", "Delete with Data…"). | Controls | | | Not Pursued |
| TUI-019 | P2-2 C-11 | Peers Endpoint shows the engine's URI text (`ipv4://107.182.123.177:42144/`). Service sends it as-is. | Tables | | | Proposed |
| TUI-020 | P2-2 C-12 | Peers Up mixes `bytes/s` with `KB/s` and `MB/s`; Encryption shows engine names (`PlainText`, `RC4Header`). | Tables | TUI-013 | | Proposed |
| TUI-021 | P2-2 C-13 | Trackers Since Scrape shows `256,204,778 hr, 48 min` for a tracker never scraped: the Service sends the engine's largest time span as seconds instead of no value. | Dates and Times | B-14 | | Proposed |
| TUI-022 | P2-2 C-14 | The Trackers Tracker column shows only tier and position (`1.1`); the Service does not send the tracker address. | Tables | | | Proposed |
| TUI-023 | P2-2 C-15 | Add Magnet has an unlabelled text area, Category below it, and Cancel and Add Magnet buttons; TVMaze uses a labelled form, a close button, and an icon Submit Magnet button. | Layout | B-04 | | Proposed |
| TUI-024 | P2-3 | Operator: overlays do not left-align their field names the way TVMaze overlays do. | Overlays and Fields | B-19, TUI-005, TUI-017 | | Proposed |
| TUI-025 | P2-3 C-17 | The History abandoned count covers all dates, but Show Abandoned keeps the current date range, so a non-zero count can lead to No History Matches. | Tables | B-09 | | Proposed |
| TUI-026 | P2-3 C-18 | History Downloaded shows "Zero KB" when nothing was downloaded, while Total shows `--`. | Overlays and Fields | TUI-013, B-20 | | Proposed |
| TUI-027 | P2-3 C-19 | The History overlay State shows `ResolvingMetadata` while the list shows "Resolving Metadata". | Overlays and Fields | B-21, TUI-004 | | Proposed |
| TUI-028 | P2-3 C-20 | History overlay values do not line up: short values sit after their labels, long values wrap right-aligned at the far edge, and the magnet takes about six lines with `magnet:?` on its own line. | Overlays and Fields | B-19, TUI-024 | | Proposed |
| TUI-029 | P2-3 C-21 | The History overlay has headings for Callback Feedback (and Payload Rejection) but none for its first nine fields; the Torrents overlay has none. | Overlays and Fields | B-16, TUI-015 | | Proposed |
| TUI-030 | P2-4 C-22 | Logs has two row controls: Recent (100 to 5,000 entries loaded from the Service) and Rows (25 to 250 per page), so the list reads "1–250 of 1,000" over 4 pages. | Tables | B-05 | | Proposed |
| TUI-031 | P2-4 C-23 | The Logs Category menu lists lowercase keys (`engine`, `runtime`), and the Event Type menu lists raw codes. | Overlays and Fields | B-21, TUI-012 | | Proposed |
| TUI-032 | P2-4 C-24 | Connection activity summary logs show Torrent ID `--` and no Show Torrent or Show History: the Service writes the torrent's ID only into Details for this event. | Overlays and Fields | B-16 | | Proposed |
| TUI-033 | P2-4 C-25 | Logs Details shows the raw JSON as one wrapped block, not indented or split into fields. | Overlays and Fields | | | Proposed |
| TUI-034 | P2-4 | Operator: TVMaze offers many ways to switch to another view already set to the related rows; TorrentCore has few of these links. | Overlays and Fields | B-16, B-24 | | Proposed |
| TUI-035 | P2-5 | Operator: the Service Settings section sidebar cannot be resized, and it should be. | Layout | B-22 | | Proposed |
| TUI-036 | P2-5 C-26 | Seven Service Settings groups sit as a narrow centred column; Categories and Cleanup are left-aligned and full width. TVMaze Controls fills the width with left-aligned groups. | Layout | B-22 | | Proposed |
| TUI-037 | P2-5 C-27 | Editable values in the Service Settings grouped form show as plain right-aligned text with no field border, like read-only rows. | Controls | | | Proposed |
| TUI-038 | P2-5 C-28 | Categories columns have fixed widths (Download Root 300 pt), so longer paths are cut off and the table does not grow with the window. | Tables | B-10 | | Proposed |
| TUI-039 | P2-5 C-29 | Restart Service and the three Cleanup delete buttons ask first but do not end in "…". | Controls | TUI-018 | | Not Pursued |
| TUI-040 | P2-5 C-30 | Engine rate limits are entered in bytes per second with "(0 = unlimited)" in the label; the rest of the app shows KB/s and MB/s. | Overlays and Fields | TUI-013, TUI-020 | | Proposed |
| TUI-041 | P2-6 C-31 | The Connection status row shows the app's current connection, not the selected profile, so a new unsaved connection also shows "Connected". | Layout | B-23 | | Proposed |
| TUI-042 | P2-6 C-32 | "Connected" has nothing under it; TVMaze shows the connected system's contract version below its status. | Layout | B-23 | | Proposed |
| TUI-043 | P2-6 C-33 | App Settings is a separate fixed 520 × 440 window that must scroll to reach Connections; TVMaze Settings is a sidebar destination in the main window with its own section list. | Layout | B-02 | | Proposed |
| TUI-044 | P2-6 C-34 | App Settings changes apply at once, with no Revert or Save; TVMaze Settings has Revert and Save in its header. | Controls | | | Proposed |

Not Pursued:

- P2-3 C-16 (History opens with From and Through set to today): as designed. Each view has its own default filters, and Reset Filters restores them.
- TUI-018 and TUI-039 (no "…" on buttons that ask first): TorrentCore buttons do not use "…". TVMaze's own confirming buttons have none either; its Acquired overlay "Delete…" and "Delete with Data…" are the exception, to be fixed in TVMaze.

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
