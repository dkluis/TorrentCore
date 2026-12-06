# Development

## Repo Layout

- `src/TorrentCore.Contracts`: DTOs and API contracts
- `src/TorrentCore.Client`: client library
- `src/TorrentCore.Core`: service-facing core abstractions
- `src/TorrentCore.Persistence.Sqlite`: SQLite persistence and migrations
- `src/TorrentCore.ServiceHost`: service host and runtime orchestration
- `src/TorrentCore.WebUI2/{Client,Shared,Host}`: desktop WebAssembly browser UI, browser connection records, and
  Kestrel gateway
- `src/TorrentCore.WebUI2/Tests`: isolated UI DTO, connection, and fake HTTP tests
- `tests/TorrentCore.Service.Tests`: automated test suite
- `Scripts/`: deployment and launch-agent scripts

## Local Workflow

Normal verification commands:

```bash
dotnet build TorrentCore.sln
dotnet test TorrentCore.sln
```

The service exposes Swagger and its OpenAPI document in every environment:

- local development: `http://localhost:5050/swagger`
- deployed default: `http://<torrentcore-host>:7033/swagger`
- OpenAPI document: `/swagger/v1/swagger.json`

Swagger does not add separate operations; it documents and can execute the same service API, including mutations.
Keep deployed service access inside the trusted LAN/VPN boundary.

## Runtime Configuration Model

`TorrentCore.Service` binds configuration from the `TorrentCore` section and validates it on startup.

Important groups:

- engine mode, ports, encryption, and connection limits
- queue and concurrency limits
- storage and download roots
- seeding and cleanup policy
- metadata recovery windows
- completion callback settings
- activity-log retention

Live settings currently include:

- VPN validation policy and check/suspension timing
- performance timing summary logging
- queue concurrency
- metadata and long-cold recovery windows
- seeding policy
- completed-torrent cleanup policy
- connection-failure log throttling
- callback settings
- category settings

Restart-required engine settings currently include:

- engine max connections
- engine max half-open connections
- engine max download rate
- engine max upload rate
- engine encryption mode

Operator UIs show both saved values and currently applied engine values so restart-required changes are visible.

## Logging And Diagnostics

TorrentCore uses a project-owned persistent logging path.

Rules:

- do not couple logging to TVMaze infrastructure
- keep service-level diagnostics in TorrentCore storage
- use runtime and activity-log behavior already implemented in the service
- connection-failure warnings are throttled to avoid log floods
- completed-torrent log pruning, when enabled, applies only to torrent-scoped activity-log rows and never to payload data

Duration diagnostics:

- `runtime.operation.slow` identifies slow synchronization, gate-wait, MonoTorrent, callback, and storage phases
- `runtime.tick.duration_summary` records minute-scale synchronization timing baselines without logging every tick;
  it is disabled by default through `RuntimeTickDurationSummaryEnabled` and suppressed during VPN degradation
- `runtime.recovery.action_completed` records each automatic recovery action, attempt number, duration, outcome,
  recovery cycle, bounded backoff timing, and long-cold cadence state
- `runtime.callback.dispatch_completed` records callback process-launch duration independently from callback feedback state
- `runtime.connection.activity_summary` aggregates per-torrent peer and connection churn over one-minute windows
- individual peer discovery, connection, and disconnection events are aggregated instead of persisted separately
- `runtime.monotorrent.cache_audit` inventories metadata, fast-resume, unmatched, and aged cache files at startup without deleting them
- slow storage diagnostics distinguish snapshot reads, projection, state writes, and history writes
- `torrent_finalization_visibility_probe` measures slow background filesystem visibility checks independently from engine synchronization
- `completion_manager_stop` measures slow background MonoTorrent completion stops independently from serialized synchronization
- `runtime.completion.manager_stop_completed` records every background completion stop duration and outcome
- `runtime.completion.manager_stop_failed` records callback-gating stop failures and retry context
- slow-operation details include subsystem, operation, duration, threshold, outcome, and torrent context when available
- runtime diagnostics store torrent context in event details rather than the torrent-scoped log column so completed-torrent log pruning preserves them

## Scripts Boundary

- deploy scripts run from repo machines
- runtime control scripts run on the actual TorrentCore host
- `--restart` is only valid when the deploy command runs on the same host as the runtime

See [docs/deployment.md](deployment.md) for the full runtime and deployment model.

## UI Baseline

TorrentCore Native and WebUI2 follow the [Native UI Baseline](https://github.com/dkluis/TVMaze/blob/master/docs/native-ui-baseline.md) in the TVMaze repository, accepted by the
operator on 2026-12-03 as the master UI baseline for all TVMaze and TorrentCore UIs (TVMaze UI-009). It sets the
operator rules (colours, text size, controls, tables, dates and times, overlays, layout, Dashboard concepts, feedback
and wording), the API boundary, and the code-component rules. Its component names are TVMaze Native's: TorrentCore
follows the rules, recoded in its own code, and shares no code or components with TVMaze. This repository links to the
baseline and keeps no copy of it. Aligning TorrentCore with it is [work-queue](./work-queue.md) item UI-001.

## WebUI2

Build only the new host and its referenced client projects:

```bash
dotnet build src/TorrentCore.WebUI2/Host/TorrentCore.WebUI2.Host.csproj -m:1 -nodeReuse:false
dotnet test src/TorrentCore.WebUI2/Tests/TorrentCore.WebUI2.Tests.csproj -m:1 -nodeReuse:false
python3 tests/test_webui2_deploy.py
```

The new tests use in-memory files, direct DTOs, disposable filesystem paths, and fake HTTP. They do not start the
service or connect to its database. Run verification sequentially.

When an operator requests a local preview:

```bash
dotnet run --project src/TorrentCore.WebUI2/Host/TorrentCore.WebUI2.Host.csproj -- --urls http://0.0.0.0:7510
```

The UI starts without a selected service. Use Connection to save and select an installation. Runtime connection
files are written under the host's working directory `Config/browser-connections`; never commit them. Managed app
installs use `~/TorrentCore/WebUI2` as that directory. Keeping the same browser address (scheme, host, and port) and
browser storage retains its identity and preferences through deployment. A different address or clearing browser
site data creates a different browser identity. The prior profiles on the host are not deleted by a deployment.

## Slice 6 History Evidence Contract

API v1 adds optional `includePayloadRejection=true` on `GET api/history`, `GET api/history/by-torrent/{torrentId}`,
and `GET api/history/filter-options`. The updated Native SDK requests it; WebUI2 explicitly opts in through the C#
client. Without it, the added `payloadRejection` / `rejectionReasons` members are omitted, preserving older Native
clients' strict decoder contract. The C# client defaults to the previous shape. The list's optional `rejectionReason`
filter matches retained evidence before its result limit. The existing persistent activity logger handles controlled
read failures; optional successful-read Debug records follow Performance Timing Summaries. No new logging framework,
recovery mutation, persistence owner, dependency, or migration is introduced.

## UI-001 History And Logs Range Contract

`GET api/history` adds optional `fromUtc` and `toUtc` (inclusive, compared with the record's last update to the
second); the date-only `fromDate` and `toDate` stay for WebUI2. Leaving out `take` already returns every matching row.
`GET api/logs` treats `take=0` as every matching row; a missing `take` still returns 100. Native sends the To bound as
the end of the stated second (`.999`), so a To of `23:59:59` includes that whole second. Both changes are additive; no
migration.
