# TorrentCore Architecture

## Purpose

TorrentCore is a standalone torrent engine product built with C# 14 and .NET 10.

It is intentionally separate from TVMaze.

## Current Product Shape

Primary components:

- `TorrentCore.Service`
- `TorrentCore.WebUI2` (desktop WebAssembly client and Kestrel host)
- Native macOS client (`clients/apple`)
- `TorrentCore.Contracts`
- `TorrentCore.Client`
- `TorrentCore.Core`
- `TorrentCore.Persistence.Sqlite`

On Arm64 macOS, the Service can be represented by the background-only `TorrentCoreService.app`. Its native launcher is
the stable process identity seen by macOS and VPN split-tunneling controls; the framework-dependent .NET Service remains
the child runtime. The launcher executes that helper from the sealed bundle while using `~/TorrentCore/Service` for
host-local configuration and installed version metadata. Packaging changes process representation only and does not
move SQLite, cache, download, category, or callback state into the sealed app bundle.

On Arm64 macOS, WebUI2 is represented by the background-only `TorrentCoreWebUI2.app`. Managed DMGs treat Service and
WebUI2 as one install, backup, recovery, and verification unit. The native `TorrentCore.app` remains a separate
drag-to-Applications client.

WebUI2 is the browser UI. Its MudBlazor WebAssembly client follows the
Native macOS actions, fields, confirmations, and settings groups, using TVMaze WebUI-2 table and overlay patterns.
The Kestrel host serves browser assets and forwards the existing service API through `TorrentCore.Client` contracts;
there are no service API, engine, or database changes. This UI is desktop-only.

Browser local storage holds a stable identity plus appearance and table preferences. The host stores that browser's
connection profiles and active selection under its external `Config/browser-connections` directory. Other tabs in
the same browser share the selection; revisions reject requests for an outdated selection. Different browsers have
separate identities. Deployments preserve this directory and do not include it in published app bundles.

Removed surfaces:

- `TorrentCore.Web`
- `TorrentCore.Avalonia`
- `TorrentCore.WebUI` (legacy Blazor browser UI, retired 2026-11-17; see
  [deployment](deployment.md#legacy-webui-retirement))

## Ownership Boundary

TorrentCore owns:

- engine lifecycle
- magnet metadata resolution
- torrent state and persistence
- queue policy and admission
- download paths
- category definitions and routing
- completion callback invocation
- file finalization checks
- seeding policy and stop conditions
- logs and diagnostics
- host-local runtime settings

TVMaze may:

- choose a TorrentCore host
- submit a magnet with a stable category key
- show lightweight torrent state
- pause, resume, or remove through the public boundary
- treat TorrentCore's completion callback as the authoritative downstream-readiness signal
- deep-link into the dedicated TorrentCore UI

TVMaze must not own:

- primary torrent administration UX
- engine configuration
- deep queue policy
- storage-path policy
- category administration
- callback command configuration
- engine persistence
- engine diagnostics

## Service Boundary

External clients should talk to TorrentCore only through stable HTTP contracts or the versioned client library.

The service reports its additive native-client contract version through `apiVersion` on health and host-status
responses. Version `1` is the current contract. Clients may tolerate a missing value while older private installations
are being updated, but must reject a future version they do not understand.

Host status reports the Service semantic version separately from its build identity. `serviceVersion` comes from the
Service assembly version; optional `serviceBuild` is the full Git commit embedded by the .NET SDK in the assembly
informational version. Operator clients shorten the commit for display but retain the full value in the HTTP contract.
Keeping the build field optional lets updated clients continue to inspect older private Service installations.

Host status also carries one count per torrent state, `waitingForFileCompletionCount` included, from the engine's
current torrents, and the row counts of the History and Logs tables (`historyRecordCount`, `logEntryCount`), counted in
the database on each request; the Native Dashboard shows them (UI-001 slice 11).

The Native Dashboard's Slow Operations graph reads the `runtime.operation.slow` entries for a date range through
`api/logs` and groups them per local hour in TorrentCoreKit; it has no Service endpoint of its own and is loaded only
when the Dashboard opens and on its own Refresh (UI-001 slice 12).

History and log filter choices come from dedicated database-backed filter-options endpoints. They return distinct
values independently of the current grid query and row limit. Operator clients load these choices when a grid opens;
normal grid filtering and periodic row refreshes do not reload them.

The maintenance boundary exposes explicit date-based log and history cleanup operations. Each selected date is
interpreted as Service-local midnight and used as an exclusive cutoff; future dates are rejected. Both operations
protect rows associated with torrent ids still present in the live `torrents` table. Log cleanup can also remove old
service-level rows, while history eligibility is based on the row's last-updated timestamp. Successful operations
write a service audit log after deletion.

Operator UIs stay thin clients over service contracts. They must not:

- call MonoTorrent directly
- mutate persistence directly
- bypass service APIs for operator workflows
- embed engine or recovery policy that belongs in the service host

The Service has one serialized VPN connection coordinator over its public-IPv4 probe, execution gate, and restartable
MonoTorrent lifecycle. The probe compares an observed address with the configured direct-ISP CIDRs: matching any
configured range means direct ISP access, while matching none means validated access without claiming a specific VPN
provider. When validation is enabled, startup leaves MonoTorrent inactive and the API available until the immediate
first check succeeds. Ready and degraded checks use their independent configured intervals and never overlap.

Automatic provider recovery runs within that same serialized coordinator. One persisted provider selection chooses
ExpressVPN or PIA; controller adapters share the existing bounded external-process runner. Recovery policy and delays
are shared, and only a successful public-IP probe can restore processing. PIA relies on operator-enabled background
mode and never modifies its routing configuration. The native macOS client exposes the selector.

A routine check does not close the execution gate or publish degraded state. A failed check closes admission before
suspending and disposing MonoTorrent. A later successful degraded check recreates and recovers MonoTorrent before
reopening admission. Activation failure retries the engine directly at the degraded interval without repeating an
already-successful VPN check. Supported settings updates wake the coordinator for immediate enable/disable behavior;
other policy changes take effect on the next scheduled check without resetting the current countdown.

The coordinator's live host snapshot also records the last completed check, preserved last successful check, next
automatic retry, current observed public IPv4 when the latest result supplied one, and a sanitized failure summary.
State-change DB logs are driven by enabled/phase/reason transitions and include both previous and new values; timestamp
updates from unchanged routine results do not create state-change rows. `/api/health` remains independent of this
processing state and stays successful while the process and persistence boundary are healthy.

Synchronization timing summaries are an optional DB-log output, not part of engine scheduling. The same live switch
also gates executable-rejection history Debug records; rejection failures are always logged. The synchronization
loop always runs. When `RuntimeTickDurationSummaryEnabled` is off or torrent processing is VPN-degraded, it does not
accumulate or write `runtime.tick.duration_summary`; re-enabling or returning to ready begins a new one-minute window.

Each synchronization tick reads the torrent table once and works from that copy; database-side queue changes and
writes refresh the affected torrent. A torrent row is written only when a durable value changed. Download/upload rates
and peer counts alone are persisted at most once a minute; the operator UIs show them live from the engine.
`LastActivityAtUtc` means real activity: a state change, downloaded or uploaded bytes increasing, metadata received, a
completion-callback status change, or an operator action. A tick that only observes a torrent, and peers connecting
without transferring data, do not advance it. History rows follow the same rule.

Each torrent's part of a tick runs in isolation: a failure skips that torrent for the tick, is logged once as
`torrent.sync.failed` per torrent and phase until that phase succeeds again, and the other torrents continue. A
repeating identical `runtime.tick.failed` is also logged once until a tick succeeds.

A torrent whose engine manager could not be loaded (at activation, or after a failed manual metadata-session reset) is
kept in `Error` and can still be removed. Removing it always deletes incomplete payload data, because MonoTorrent
preallocates full-size files that cannot be trusted; data of a completed torrent is kept. It loads again at the next
service restart or VPN reactivation. A manual metadata-session reset makes one re-add attempt and does not retry inside
the operator request.

## Media Payload Rejection

For the existing `TV` and `Movie` category keys, MonoTorrent's resolved manifest is inspected using the Service's
own `RequiredVideoExtensions` and `ProhibitedPayloadExtensions` runtime settings. Defaults are `.mkv,.mp4` and
`.exe,.iso,.7z,.zip`. A prohibited file rejects the whole payload even alongside video; no qualifying video rejects
subtitle/archive-only payloads. Matching uses final extensions case-insensitively. Rules loaded at Service startup apply to existing/new torrents. Saved list edits take effect only after
Service restart; no per-torrent policy copy or submitter-supplied policy is stored. Unresolved
metadata remains pending. An empty manager file list also defers inspection and completion to a later synchronization
pass; it does not establish a `MissingVideo` rejection. Music, Audiobook and uncategorized work remain outside this
feature. Inspection uses in-memory manifest paths and does not extract archives, inspect media bytes or add
tracker/network operations.
Detection blocks queue admission and normal completion callbacks and stops the manager.
The recorded cleanup paths must pass the existing download-root safety checks before the rejection is saved and the
torrent is removed. An unusable plan leaves the stopped torrent available and cleanup unconfirmed.
Removal no longer depends on a preliminary TVMaze season check. Per the operator's October 21 decision, all TV/Movie
invalid media payloads are rejected, including an unexpected season pack. After removal and awaited file deletion are
confirmed, TorrentCore launches its configured one-shot completion callback command with `--payload-rejection`.
The JSON request is delivered through standard input; the updated TVMaze `TransmissionDoneCallback` application uses
the same DB-backed API configuration and optional overrides as normal completion handling to POST
`DeletedIncludingData` to the existing rejection endpoint. A successful exit and matching structured acknowledgement
are required. No additional URL/key settings are required. An unavailable callback/API or lost reply leaves the
notification pending under the same event ID; it does not undo confirmed cleanup. Deploy the updated callback app
with the Service. Older completion-only apps cannot acknowledge rejection and are given no completion name.
Deletion and notification run outside engine synchronization. The callback task is polled without holding a runtime
tick waiting for the process/API reply. Routine rejection-history scans do not emit success rows every tick. History
read/write Debug details follow the Performance Timing Summaries switch; rejection actions and scan failures retain
their logging regardless of that switch. Ordinary manual delete-data remains unchanged.
TVMaze owns operator reporting and saved-alternate/reset recovery for individual episodes/movies; season packs have
no automatic replacement/reset. Only the recorded individual episode is unmarked remotely and locally when needed.

Progress is stored on the existing history row by migration 23, using the torrent UUID as the notification event ID.
Restart reconciliation resumes removal/deletion/notification while that history remains retained. A lost final reply
reuses the event; confirmed data deletion is not repeated just to retry notification. Retained history explicitly marked
`executable_payload_rejected` or `media_payload_rejected` blocks that hash at admission, including manual submissions and persistence-only admission
while VPN processing is disabled. Normal history cleanup removes that block; no permanent blacklist or separate queue
is added. The existing insert transaction repeats the history check to close admission/removal races. TVMaze keeps
ownership of candidate selection, companion protection, status reset, Errors, Action Items and
V2 summaries. Unlinked manual magnets get rejection reporting without guessed media recovery.

The one-shot rejection payload carries its reason (`Executable`, `ProhibitedExtension`, `MissingVideo`) and actual
file evidence, not validation settings. Deploy TVMaze APIComplete 1.8.0/callback/FileOps 1.4 and TVMaze schema 10 before
the new producer. TVMaze remains responsible for its own local FileOps policy, operator reporting and recovery.
TorrentCore stores additional evidence in the existing history JSON and uses existing key/value runtime settings;
no additional SQLite migration/table or retention exception is needed. An intentionally disabled callback completes
local rejection as `NotificationNotRequired`; an enabled but unavailable/misconfigured callback stays pending.
TorrentCore API v1 gains additive settings fields. Slice 6 adds read-only rejection evidence/filtering in Native
1.1.0 build 18 and WebUI2 History; see [operator settings](operator-settings.md#inspecting-media-payload-rejections-slice-6).
Evidence is opt-in so older strict Native decoders retain their existing response shape.
The operator accepted the CA-Server rejection/alternate test as sufficient to begin Slice 6; UI acceptance remains
separate CA-Server work. Normal valid-media completion is already accepted.

## Engine Dependency

- TorrentCore pins MonoTorrent `3.0.2` as the production baseline.
- Do not use `3.0.3-alpha.unstable.rev0049`; its outgoing-connection retry path can leak the host-wide open-connection
  count after encryption or handshake failures and eventually suppress every new connection attempt.
- Evaluate later MonoTorrent prereleases as isolated upgrades with a sustained peer-churn test before changing the
  production baseline.

## Queueing And Lifecycle Rules

- TorrentCore accepts and persists incoming magnets even when runtime capacity is full.
- Active metadata-resolution and active-download limits control execution, not admission.
- A host-level execution gate separates durable magnet admission from MonoTorrent execution. Closing it immediately
  prevents new engine operations and drains work already admitted before closure. Magnet validation, category/root
  checks, SQLite persistence, and history creation remain available without creating a MonoTorrent manager.
- While the execution gate is closed, accepted magnets persist as queued runnable intent. Torrent list/detail and
  history reads remain available, while engine-dependent reads and torrent mutations return
  `503 vpn_egress_not_validated`. VPN degradation is not represented by rewriting each torrent's queue position,
  desired state, or wait reason.
- `IMonoTorrentLifecycle` serializes explicit activation and suspension. Activation creates a new `ClientEngine` from
  the latest effective SQLite settings and recovers durable torrents. Suspension drains admitted work, cancels and
  resets adapter-owned background coordinators, persists current progress while retaining torrent state and desired
  intent, zeroes live peer/rate values, disposes the engine, and clears every manager/runtime registry.
- VPN-triggered suspension does not call MonoTorrent's graceful stop path because that path performs final tracker
  announces. Normal Service shutdown may stop gracefully before disposal. Downloaded files and the external
  `monotorrent-cache` remain in place for later recovery.
- A degraded reboot never needs an in-memory engine state to survive. Persisted validation enablement forces a fresh
  check before activation. Magnets accepted while degraded remain in SQLite and recover after a later successful check.
- Every active metadata resolution reserves one future download slot. The effective metadata-resolution limit is the
  lower of the configured metadata limit and the download capacity not already claimed by resolved runnable torrents.
  This prevents MonoTorrent's automatic metadata-to-download transition from oversubscribing the download limit.
- Queue reconciliation releases excess metadata reservations before starting resolved queued downloads. The combined
  active metadata-resolution and download count is therefore not increased beyond `MaxActiveDownloads` by
  metadata-to-download handoffs, live setting reconciliation, or pause/resume queue reshuffling. When an operator
  lowers the limit below current activity, reconciliation stops the existing excess before admitting replacement work.
- Queued torrents wait inside TorrentCore until slots open.
- Runnable work has a durable ordinary queue order. New magnets and normal resumes enter at the tail; migration
  backfills older rows by added time and torrent id.
- Make Next adds a durable global priority order across unresolved and resolved queued work. Resolved work consumes
  priority on download admission. Unresolved work retains priority while its protected metadata attempt is active, so
  lower-priority work and ordinary downloads cannot immediately displace it. It never displaces an active download or
  raises the combined active-work ceiling.
- Make Next and Resume Next capture the current `PriorityMetadataAttempts` allowance. After each unsuccessful metadata
  time slice, the magnet moves to the priority tail with one fewer attempt. After the final attempt it moves to the
  ordinary metadata tail. Metadata success consumes priority. Order and remaining attempts survive restart.
- Hold excludes queued work until no non-held runnable work remains queued. Automatic release consumes the hold and
  preserves ordinary order. Pause remains a separate indefinite operator state and clears priority and Hold intent.
  Pause is allowed only while resolving metadata, queued, or downloading (operator, 2026-12-06); in any other state the
  Service refuses it with `invalid_state`. A refused action carries the same reason sentence as its unavailable flag,
  and while an automatic metadata reset runs every action, Remove included, is refused with "An automatic metadata
  reset is already running." (operator, 2026-12-06).
- Incomplete paused work can Resume at the ordinary tail, Resume Next into priority order, or Resume on Hold. These
  transitions and their queue diagnostics survive Service restart.
- An unresolved magnet may occupy a metadata reservation for at most the configured metadata-resolution time slice
  while another unresolved magnet is waiting. Expired resolvers yield only enough slots to dispatch waiting work.
  Active non-expired attempts stay in place, never-tried magnets run before previously yielded magnets, and yielded
  magnets retry in oldest-yielded order. A lone unresolved magnet is not rotated.
- Metadata attempt and last-yield timestamps are durable. Recovery refresh, restart, and reset actions do not extend
  the active time slice; an operator pause releases the attempt clock.
- An incomplete active download receives a separate durable no-payload-progress clock. Only an increase in the
  monotonic completed-piece byte count restarts it; transfer rate, peers, tracker results, and protocol traffic do not.
  The clock continues across Service/VPN engine recreation, while ordinary queued, Held, and Paused time is excluded.
- When eligible runnable work is still waiting after normal admission, downloads whose payload clock exceeds
  `DownloadNoProgressTimeSliceMinutes` may yield. Reconciliation selects the oldest no-progress start first, with
  torrent id as the tie-breaker, and stops only enough downloads to usefully fill waiting slots. A lone stale download
  is never stopped merely because its interval expired.
- Automatic download yield retains runnable intent, partial payload, recovery history, and a durable last-yield time.
  It is neither Pause nor Hold. Priority work remains first; ordinary unresolved and resolved work that has not already
  auto-yielded runs before automatic retries; retries run in oldest-yielded order. Readmission starts a fresh full
  interval.
- Torrent summary/detail contracts expose the durable no-progress start, most recent automatic-yield time, current
  automatic-retry class, and the distinct `AutomaticallyYieldedDownload` wait reason. Both operator UIs render these
  values directly, so polling and Service restart do not require client-side inference.
- Download rotation is fail-closed. A failed stop ends rotation for that tick without bypassing the oldest candidate.
  The yielded state is persisted before any replacement starts. An uncertain persistence result admits no replacement
  and is verified before the original manager can restart, preventing a falsely yielded or doubly admitted torrent.
- Automatic recovery applies only to torrents occupying active metadata-resolution or download slots; queued and
  terminal torrents do not run recovery actions.
- Repeated cold recovery cycles use bounded progressive backoff (`1x`, `2x`, `4x`, then `8x`) from the configured
  stale and restart-delay windows. Useful peer or transfer activity immediately restores the normal cadence.
- Downloads that remain continuously cold beyond the configured long-cold threshold switch to one recovery action per
  configured interval, alternating peer refresh and restart. Useful activity exits long-cold mode immediately.
- Automatic restart transitions preserve accumulated cold-recovery state; time spent waiting in a runnable queue is
  excluded from the cold duration.
- The continuous cold timestamp is persisted across service restarts. When the configured abandonment window expires,
  TorrentCore removes the torrent and partial payload without invoking completion processing, prunes torrent-scoped
  logs, and retains the cleanup reason in torrent history.
- History stores a structured cold-abandonment removal kind. History queries apply inclusive local From/Through dates
  to `last_updated_at_utc` for every outcome and return newest updates first. Both operator tables show Last Updated;
  detail views retain Submitted and the other lifecycle timestamps.
- Incomplete content is distinguished from completed content by explicit policy and engine-observed file state, not by guesswork.
- Torrent list and detail reads do not wait behind serialized MonoTorrent lifecycle work. They project from a
  concurrency-safe manager snapshot and use persisted state when a manager is temporarily absent during a transition.
- Automatic metadata-session resets run as single-flight host-wide background work. The affected manager is detached
  with a brief registry mutation, while stop, remove, and recreation run outside both global engine gates. Other
  torrents continue synchronizing. A reset exceeding the configured stuck threshold remains quarantined until the
  underlying MonoTorrent operation actually finishes and opens a fixed five-minute circuit breaker. After cooldown,
  one half-open reset probe may run. Failed recreation retries every five seconds until success or service shutdown.
- Manual metadata-session reset remains a synchronous operator action.
- Forced recovery announces run outside serialized synchronization, are deduplicated per torrent, and use a bounded tracker-announce window.

## Category Routing And Callback Rules

- Category keys are stable API identifiers such as `TV`, `Movie`, `Audiobook`, and `Music`.
- Clients submit category keys, not raw filesystem paths.
- TorrentCore resolves the effective download root and callback routing at add time.
- Both the host default and category-specific download roots must be accessible before a magnet is accepted.
- Category edits affect future torrents only. Existing torrents keep their persisted routing values.
- If `CategoryKey` is omitted, TorrentCore currently falls back to the host-global `DownloadRootPath`.

Completion callback rules:

- TorrentCore reuses the shared TVMaze-style callback entrypoint instead of inventing a second callback stack.
- TorrentCore invokes the callback only after the downstream-visible final payload path is ready.
- A successful process start completes dispatch; TorrentCore does not wait for the callback process to exit.
- Downstream completion is reported independently through the callback feedback API and may arrive much later.
- TorrentCore does not treat the engine's first internal completed edge as sufficient by itself.
- Transient MonoTorrent progress values during starting, hashing, queued, or downloading states do not establish completion; completion timestamps require a completed or seeding lifecycle state.
- TorrentCore may expose the validated final payload path through `TORRENTCORE_FINAL_PAYLOAD_PATH`.
- TorrentCore does not delete final payload files during callback finalization.
- Downstream systems must not infer payload readiness by independently scanning download paths or filenames.
- Final-payload filesystem visibility probes run as deduplicated per-torrent background work and never hold serialized engine synchronization.
- Completion-time MonoTorrent stops run as deduplicated per-torrent background work when the seeding policy has been
  reached. Callback dispatch remains gated until both payload visibility and the manager stop succeed.
- Applying a seeding stop policy is a durable per-torrent transition. The service records
  `torrent.seeding.stopped_policy` only when that transition is first applied, not on later synchronization ticks or
  after restart.
- Serialized synchronization consumes completed probe and stop results and remains the sole owner of persisted
  callback-state mutations.
- Completed, stopped torrents leave the per-tick synchronization path after callback dispatch or terminal callback state.
- Waiting-for-feedback torrents are updated by the feedback API rather than periodic filesystem polling.
- Finalization visibility checks run only at the completion edge, while pending finalization, or during an explicit retry.

See [docs/decisions/current-decisions.md](decisions/current-decisions.md) for the extracted appendix with the current durable routing, callback, and history rules.
