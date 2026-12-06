# Testing

## Standard Commands

```bash
dotnet build TorrentCore.sln
dotnet test TorrentCore.sln
```

## Test Scope

The current suite focuses on service, persistence, engine-adapter, and client-boundary behavior.

Representative coverage areas:

- media payload rejection in TV/Movie categories: direct-input and fake-I/O cases cover save-before-removal,
  empty-file-list deferral followed by populated-manifest inspection, cleanup-path validation before removal,
  no preliminary season/API exchange, deletion failure, callback invocation with blank API overrides, nonblocking
  callback polling, structured
  acknowledgement validation, lost notification replies and retained-history admission errors. Process configuration
  tests do not launch processes. Dedicated disposable SQLite tests check quiet routine scans with retained failure
  logging, live Debug gating by the existing Performance Timing Summaries switch, migration 23, restart state,
  preservation by ordinary history writes and removal of the admission block by unchanged history cleanup. These tests
  never use installed TorrentCore storage or a TVMaze database. Physical removal and cross-service acceptance belong
  to the operator-controlled CA-Server Test installation.

  October 28 empty-manifest/cleanup-plan correction: the Service test-project build passed without warnings or errors,
  and 64 selected policy, rejection-coordinator and callback cases passed. These cases use direct inputs and fake I/O;
  they access no database, engine, callback process or external service. Installed metadata-transition and physical
  cleanup acceptance remain separate operator-controlled Test checks.

  October 22 Debug-switch verification passed 10 selected Service tests: rejection-history persistence/logging,
  live synchronization-summary switching and operation-duration diagnostics. Persistence cases created disposable
  temporary SQLite databases; other cases used fake adapters/log collectors. Both web builds passed; WebUI2 retained
  two NU1903 warnings for its existing WebAssembly Server 10.0.1 dependency. Two selected Swift package tests covering
  the shared settings help catalog and settings request mapping also passed. No installed runtime was started.

  October 25 expanded-policy verification passed 56 selected Service cases covering configured video/prohibited
  matching, mixed and subtitle/archive-only payloads, cleanup/recovery evidence, retained-history admission,
  callback behavior, settings persistence and OpenAPI synchronization. Runtime-setting tests prove saved list edits
  leave the startup policy active and flag a restart, and that a fresh Service instance loads the saved lists.
  They use fake engines and isolated temporary SQLite roots. Three direct WebUI2 settings-mapping cases and two
  selected Swift help/request cases passed. Both web builds and the unsigned Native macOS build passed; the existing
  WebUI2 dependency warnings remain. Expanded-policy CA-Server acceptance is still separate; normal valid-media
  completion is already accepted, and a live FileOps rejection test is not a gate.

- deterministic VPN-egress coverage for controllable time, scripted HTTP outcomes, typed/bounded IPv4 response
  parsing, multiple direct-ISP CIDRs, timeout and cancellation behavior, stable endpoint-failure reasons, and
  change-suppressed DB logging; these tests require neither Internet access nor ExpressVPN
- serialized VPN coordinator coverage for non-blocking degraded startup, persistence-only admission, automatic
  recovery, non-disruptive routine checks, supported settings enable/disable transitions, and direct engine retry after
  an activation failure; host telemetry coverage verifies current-address rules, preserved last success, automatic
  retry scheduling, sanitized endpoint failures, and previous/new state-log details
- isolated ExpressVPN recovery coverage verifies the two-check interlock, successful MonoTorrent suspension before any
  provider read or mutation, connect-only and disconnect/connect ordering, two-attempt launch and reconnect exhaustion,
  continued degraded validation, additive host telemetry, stable activity events, and unchanged-poll log suppression;
  these tests use a fake controller and never contact the installed ExpressVPN application
- PIA controller and coordinator coverage uses fake processes/providers for documented state parsing, five-second
  command limits, 60-second transition bounds, connect-only and disconnect/connect recovery, provider isolation,
  unavailable-controller behavior, and continued detection of manual recovery; native tests verify exclusive provider
  switches and request encoding. PIA live Service-context command access and outage recovery require separate acceptance.
- authorized Arm64 deployment observations have verified live connect-only recovery, live connected-but-degraded
  disconnect/connect recovery, and fail-closed validation before MonoTorrent activation after a Service-instance
  change; application launch, attempt exhaustion, and cancellation remain pending live-integration evidence and are
  not exercised by the ordinary suite
- default-open execution-gate drain behavior; closed-gate persistence-only magnet admission, normal acceptance errors,
  constrained save paths, structured unavailable actions, readable diagnostics, and full-restart durability without
  initializing MonoTorrent
- restartable MonoTorrent activation/suspension, concurrent single-flight requests, repeated cycles, full engine and
  manager release, durable intent/live-stat projection, recovery after an injected snapshot-flush failure, latest
  persisted engine settings on recreation, and cold Service restart while the execution gate remains closed
- engine-instance lifecycle observation and a sanitized CA-Desktop deployment layout for later VPN-gating and app
  packaging slices
- VPN-setting defaults, SQLite/API round trips and restart persistence, IPv4 CIDR canonicalization, additive-client
  compatibility, and structured rejection of unsafe endpoints, IPv6/invalid CIDRs, and invalid intervals/timeouts,
  including the independent engine-suspension timeout
- performance-summary coverage verifies default-off and live enablement behavior, no synchronization change, and
  discarded partial windows across disabled and VPN-degraded periods
- native client refresh coverage keeps host status current on Torrents and History; the Arm64 macOS build verifies the
  processing-paused overlay that leaves Refresh available
- API behavior, including Service semantic-version and Git-build identity reporting
- launch-agent restart-label resolution, including the native supervisor helper's `XPC_SERVICE_NAME=0` context
- Arm64 Service app packaging coverage for fixed bundle identity/version, macOS 26 minimum, native UI icon reuse,
  framework-dependent Runtime layout, embedded Service-only deployment resources, distinct Mach-O UUIDs, LAN binding,
  mutable-data exclusion, and separate unsigned/Developer ID verification
- SQLite schema migration and persistence
- torrent state persistence and restart recovery
- history-store and history-service behavior
- callback finalization and callback lifecycle processing
- category routing
- seeding policy, including durable single-event application across reevaluation and restart
- metadata recovery, host-wide background-reset single flight, stuck quarantine, circuit breaking, and connection
  policy behavior
- strict metadata-to-download admission, including a deterministic 20-magnet transition simulation and a real
  MonoTorrent 20-magnet queue burst
- durable metadata-resolution time slicing, never-tried-first rotation, oldest-yielded retry order, and one yield log
  per rotation
- protected priority-metadata attempts, priority-tail rotation, final ordinary-tail expiry, restart persistence, and
  the configurable future-action allowance
- durable payload-progress clocks, including first observation, zero growth, positive completed-piece growth,
  peer/rate independence, recovery suspension, automatic-yield readmission, and terminal-state clearing
- stale-download selection with no-waiter protection, oldest-clock/torrent-id ordering, exact replacement counts,
  priority/ordinary/automatic-retry ordering, and retained partial-payload state
- summary/detail OpenAPI coverage for durable rotation diagnostics, Apple generated-client decoding, both-UI settings
  validation, and distinct automatic-yield presentation
- History service coverage proving Last Updated ordering and inclusive filtering across outcomes, including a record
  submitted before the requested range but updated inside it
- data-path cleanup
- client options and path defaults
- normalized OpenAPI contract generation for native clients

## Native Apple Contract

The committed Apple contract is
`clients/apple/Packages/TorrentCoreKit/Sources/TorrentCoreAPI/openapi.json`. The normal .NET suite compares it with a
normalized document produced by an in-process Development test host.

After an intentional public service-contract change, regenerate it with:

```bash
TORRENTCORE_UPDATE_OPENAPI=1 dotnet test \
  tests/TorrentCore.Service.Tests/TorrentCore.Service.Tests.csproj \
  --filter FullyQualifiedName~OpenApiContractTests
```

Then run the normal .NET suite and the Swift package tests. Live Apple integration remains opt-in through
`TORRENTCORE_INTEGRATION_BASE_URL` and is read-only unless the operator explicitly approves a mutation.

The separately gated `liveDisposableMutationSequence` also requires
`TORRENTCORE_ALLOW_DISPOSABLE_MUTATION=1`, the disposable magnet URI and expected info hash, and the exact live enabled
category display name. It refuses an existing hash, scopes every action to the ID returned by add, removes with data
deletion enabled, and attempts cleanup after a partial failure. Never commit those live values.

Milestone 2 shared-state tests cover device-local profile persistence, URL normalization, active profile isolation,
client-wide refresh preferences, open-context request routing, foreground/background behavior, last-known stale state,
single-item mutation refresh, and rejection of late responses from a previous profile.

Milestone 3 adds shared tests for version 1-to-2 client-preference migration, Auto Refresh disablement, combined
torrent-list and selected-detail refresh, WebUI-equivalent torrent filtering, and 25/50/100/250-row local pagination.
Milestone 4 adds shared tests for targeted History, Logs, peers, trackers, and Service Settings reads; separate
abandonment history; independent feature snapshot state; and single-item operational mutations
with authoritative refresh. Its signed fixture UI suite covers the existing torrent inspector and removal confirmation
plus automatic History, Logs, and Service Settings loading without manual refresh. The post-parity refinement coverage
also verifies the shared settings-help catalog, native help popovers, constrained service-setting selectors, and
show/hide behavior for the Torrents, History, and Logs inspectors. Service Settings UI coverage also verifies populated
Downloads values and the inline category grid. Runtime-settings mapping coverage verifies that the metadata-resolution
time slice, priority metadata attempts, automatic-reset stuck threshold, all VPN egress policy fields, and Performance
Timing Summaries survive
draft creation, request encoding, save, and returned-value reconciliation.
Native contract coverage also verifies that the optional full Service build commit maps through the generated client;
older Service responses that omit it remain supported.
The live read-only probe also decodes History, Logs, runtime settings, peer/tracker diagnostics, and history detail
when corresponding records exist.

Milestone 5A adds direct coverage for denied and interrupted networks, read and mutation timeout meaning, late
old-context responses, restart recovery retries, changed service-instance identity, and the agreed fixture maxima of
100 torrents, 500 history rows, 5,000 log rows, 250 peers, and 50 trackers. A changed instance must clear cached remote
snapshots, preserve device profiles and preferences, and reload only the open feature context.

Milestone 5B coverage verifies the additive History callback Final Result summary contract, generated Swift mapping,
Summary fallback from display message to Final Result, the four callback feedback fields in the History inspector, and
copying the complete stored magnet URI to the macOS pasteboard.

UI-001 slice 2 adds `nativeViewsUseThemeRolesInsteadOfLiteralColours`: Native views must use `TorrentCoreMacTheme`
roles, never a literal colour.
Slice 3 adds `nativeViewsUseSharedTextStylesInsteadOfFixedFonts`: views use `torrentCoreFont`, never a fixed font or
size, so all text follows the Text Size setting. The package test `textSizeStepsRunFromSmallerToLargest` covers the
five sizes.
Slice 4 adds `nativeViewsUseSharedValueFormattersInsteadOfOwnPlaceholdersAndUnits`: views take missing values, sizes,
rates, and export dates from `TorrentCoreDisplayFormatter`, never `"--"`, `"N/A"`, a byte formatter, or an ISO date
formatter of their own. Package tests cover local `yyyy-MM-dd HH:mm:ss` timestamps, KB sizes and rates with `—` under
half a kilobyte, `HH:mm:ss` durations, and stored codes shown as words.
Slice 5 adds `refreshLivesInTheMainToolbarAndColumnsKeepTheSharedMinimum`: Refresh appears only in the main toolbar
(sheets use the button-less ⌘R), the main toolbar is plain, never customisable, and every column minimum is
`TorrentCoreMacTableColumnSizing.minimumWidth` (16 pt). The package test `tablePageSizesMatchTheBaseline` covers Rows.
Slice 6 adds `filterBarsShareTheButtonsAndDateTimeFiltersAndLoadWithNoRowLimit` (Torrents, History, and Logs use
`TorrentCoreMacFilterButtons`; no view filters as you type, has its own filter button or History/Logs date picker, or
asks for a row limit), `dateTimeBoundsIncludeTheWholeStatedSecondOrDay`, and
`tableFiltersSaveAndRestoreAndTorrentsKeepEarlierSavedChoices`. The package test
`historyAndLogDateRangesGoToTheSecondWithNoRowLimit` covers the History `FromUtc`/`ToUtc` and Logs `take=0` requests;
the Service tests cover both in `GetHistory_ReturnsNewestFirst_AndSupportsExplicitFilters` and
`GetRecent_TakeZeroReturnsEveryMatchingRow_OtherTakesKeepTheirLimit`.
Slice 7: `MonoTorrentEngineAdapterDiagnosticsFormattingTests` covers the Peers endpoint (`address:port`, IPv6 in
brackets), the tracker address (host and port only, never a path, query, or user information), "never" sent as no
value, and the connection activity summary log carrying its Torrent ID. The package test
`trackersReadTheAddressAndNeverAsNoValue` reads the new tracker `address` and an older Service reply without it;
`trackerExportKeepsEveryReceivedFieldInStableOrder` covers Address as the first export field.
Slice 8: `ServiceListsReasonsAndWordingTests` covers the allowed values and their labels (the controller is called
directly, with no host or database), the Pause states, every action reason, the automatic metadata reset reason, the
callback labels, and the VPN sentences. The package tests `allowedValuesReasonsAndLabelsComeFromTheService` and
`allowedValuesLoadOncePerConnection` cover reading them; the Mac source test
`nativeViewsTakeListsAndOperatorWordingFromTheService` refuses copies of the lists and sentences in the Mac views.
`Refusals_GiveTheSameReasonAsTheFlag` covers the refusal sentences; `AddMagnet_ReturnsConflict_ForPersistedDuplicate`
and `ClosedGate_PreservesMagnetCategoryAndDuplicateAcceptanceChecks` cover the duplicate reply naming the existing
torrent. The package tests `allowedValuesThatFailToLoadFailTheConnectionUntilTheyLoad`,
`allowedValuesThatCannotBeReachedMarkTheConnectionOffline`, and `allowedValuesReloadInTheSameRefreshWhenTheServiceRestarts`
cover the lists as part of connecting; `removeRefusedByTheServiceShowsTheServiceMessage` covers Remove's `409`.

The `TorrentCoreMac` scheme includes a unit target and a fixture-only UI target. Compile both without launching an app:

```bash
xcodebuild \
  -project clients/apple/TorrentCoreApple.xcodeproj \
  -scheme TorrentCoreMac \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -skipPackagePluginValidation \
  SYMROOT=/private/tmp/torrentcore-apple-test-products \
  OBJROOT=/private/tmp/torrentcore-apple-test-intermediates \
  CODE_SIGNING_ALLOWED=NO \
  build-for-testing
```

The unit target runs inside the TorrentCore app as its test host, which loads the saved connection; do not execute it
while that connection points at a live installation.

Run `TorrentCoreMacUITests` only from a normal development-signed test build. The target supplies
`--torrentcore-ui-fixtures`, which uses an in-memory service and never reads a saved endpoint or contacts a live
TorrentCore installation. Do not execute an unsigned UI-test product because macOS rejects it before test bootstrap.
The private `--torrentcore-ui-large-fixtures` mode provides the agreed maximum collections to UI automation under the
same no-network boundary. The July 25, 2026 Milestone 5A signed fixture run passed all six UI tests, including keyboard
navigation, initial Add Magnet focus, and large-list pagination.

Production Swagger availability is verified by `OpenApiContractTests` alongside normalized contract comparison.
The same contract regression requires every `ServiceProblemDetailsDto` response to advertise
`application/problem+json`, matching the service's existing runtime response. Swift transport coverage verifies that
this media type is decoded into a structured operator-facing service error.

Milestone 5B also compiles direct checks for the device-local System/Light/Dark appearance choices and intentionally
narrow Add Magnet validation. The validation catches non-magnet text and missing or empty `xt` values without
duplicating MonoTorrent's authoritative parsing.
Refresh regression coverage drives more than one Peer and Tracker request through the shared global interval, verifies
that cancellation stops a visible view's task, and separately proves that Add Magnet categories and Service Settings
remain independent one-time master-data loads.

Milestone 5C adds a fail-fast release preflight and a repeatable Developer ID/notarization workflow. Its repository
surfaces can be checked without release credentials:

```bash
zsh -n Scripts/release-macos-app.zsh
plutil -lint clients/apple/ExportOptions-DeveloperID.plist
./Scripts/release-macos-app.zsh --help
```

On the designated release Mac, `./Scripts/release-macos-app.zsh --check` additionally requires a valid
`Developer ID Application` identity for Team `5GRR76N48V` and the local `TorrentCore-notary` Keychain profile. The full
release command archives, exports, signs, notarizes, staples, and verifies the DMG. Separate-Mac installation and
Gatekeeper acceptance belong to Stage 5D rather than routine fixture testing.

The Service/WebUI deployment DMG has a separate acceptance boundary from the native app DMG. Its release smoke test
must verify Developer ID signatures plus JIT and shared-runtime library-validation entitlements on both framework-
dependent apphosts, the signature on every native Mach-O dependency, an accepted and stapled DMG, and a direct-email
install on the target Mac without any xattr clearing.

The standalone Arm64 Service app proof uses the commands in the
[deployment guide](deployment.md#arm64-service-app-bundle). The builder always runs the unsigned structural verifier;
supplying `--signing-identity` additionally runs the Developer ID verifier. The August 10, 2026 Slice 7 proof passed
with Service `0.6.0` build `1`, Team `5GRR76N48V`, the required framework-dependent .NET entitlements, and an isolated
loopback launch using temporary storage/download roots. It did not replace or restart the active Service LaunchAgent.

Slice 8 adds a TorrentCore-owned, manifest-free combined Service/native-UI DMG boundary. Focused acceptance builds the
real signed Arm64 Service payload and native UI for a required Dick/Tom installation label and CPU choice, verifies
both app signatures, embedded version metadata, the root `Applications` link, release metadata, and package checksums,
and runs `install.zsh plan` plus
`install.zsh dry-run` against the staged or mounted package. These checks must resolve only the approved
`~/Applications/TorrentCore`, `~/TorrentCore`, and Service LaunchAgent locations and must write no filesystem or
launchd state. The Service deployer must not touch `/Applications/TorrentCore.app`; its installation remains the
runbook-directed manual drag after Service verify. The final DMG additionally requires clean committed source plus
outside-sandbox notarization, stapling, Gatekeeper, and disk-image verification; a broad product test-suite rerun is not
part of this packaging-only proof.

The October 25 combined-package identity correction passed shell syntax checks and isolated direct-input checks
for Xcode Release identity loading, exact Native builder arguments, malformed/missing and invalid identity refusal,
separate managed/Native `release.json` identities, and README rendering. That packaging-only checkpoint used Native `1.0.0`/build `17`;
managed identities remain `0.8.0`/build `15`. Verification used temporary files only and did not stage a release,
archive an app, sign/notarize a DMG, access a database, or change installed services.

The August 5 Dick Intel deployment release added distinct native supervisor launchers at the established Service and
WebUI executable paths while retaining the framework-dependent apphosts as sibling `.apphost` helpers. Release
verification proved distinct launcher UUIDs, valid signatures on all five Mach-O payload files, both required .NET
entitlements on each helper, and every internal package checksum. Apple accepted submission
`b4404683-2c07-4939-abe7-63c627ac886f`; the final DMG checksum is
`a8c8b6be577efa5ab3c2dbc3f0972cc97686f77b7638206121d2463a6704e5f1`.

The 0.5.1 connection-leak hotfix passed all 206 .NET tests, including launch-agent restart-label regression coverage.
Its Dick Intel Service/WebUI deployment DMG was accepted and stapled under Apple submission
`ca9d691f-dcf4-40ff-b573-2577f35ace86`; the final checksum is
`cf4d0d59a9e9a48b7234cd3213942837b2dae49f8694f7a25f42c45d45fe0502`. The copied artifact passed code-signature,
stapler-ticket, disk-image, Gatekeeper, internal-checksum, distinct-main-UUID, and helper-entitlement verification.

The first complete release run passed on July 26, 2026. Apple accepted the 0.1.0/build 1 notarization submission, and
the final copied DMG independently passed code-signature, stapler-ticket, disk-image checksum, and Gatekeeper
assessment.
The 0.2.0/build 2 upgrade candidate completed the same release workflow on July 26, 2026. Apple accepted submission
`f6dd6d0f-fa7e-4b5c-9260-2387f7cdecfd`; the copied DMG passed signature, stapler-ticket, disk-image, and Gatekeeper
checks. Installation over 0.1.0 subsequently passed operator upgrade acceptance.
The 0.2.1/build 3 compatibility hotfix also completed the release workflow on July 26, 2026. Apple accepted submission
`72257d2e-d315-40dc-a315-71530bfdd9af`; the copied DMG passed signature, stapler-ticket, disk-image, and Gatekeeper
checks. Its focused signed UI test passed on macOS 26. Subsequent separate-Mac testing on macOS 27 proved the same
split-view constraint abort could still occur after saving a connection, so the compatibility fix was incomplete.
The 0.3.0/build 4 UI-refinement update completed the release workflow on July 27, 2026. Apple accepted submission
`cea84cc3-1f89-49fa-9766-8c12dd6cd597`; the copied DMG passed signature, stapler-ticket, disk-image, Gatekeeper, and
checksum verification. Its SHA-256 checksum is
`eec8762805329edbe626b425484e57ef20b0c8335836aa60ca7422dc611e3f27`. Separate-Mac upgrade acceptance passed on
Apple Silicon macOS 26. On macOS 27, saving a connection reproduced the split-view abort in 0.3.0 and then in
downgraded 0.2.1 with the same persisted state. The stable-layout follow-up adds a signed UI regression that launches
directly into a saved active connection at the 1000×650 minimum size, verifies that Connection maintenance actions
remain above the global status bar, and verifies sidebar hiding without resizing the content. Its focused signed run
passed on macOS 26; separate macOS 27 confirmation remains pending.
The 0.3.1/build 5 stable-layout update completed the release workflow on July 27, 2026. Apple accepted submission
`d0ee05c1-d3a0-4434-9314-94ba3f841cd5`; the copied DMG passed signature, stapler-ticket, disk-image, Gatekeeper, and
checksum verification. Its SHA-256 checksum is
`b4c746f3fa62c0cf47af52e9b3bc324de6239754ef4e4d58ae74a19ce14bb87d`. Separate-Mac upgrade and saved-connection
startup acceptance on macOS 27 remain pending.

The July 28 Service Settings Cleanup refinement passed all 182 Service tests and all 33 shared Apple package tests.
The signed macOS run passed five unit tests, including the seven-day/30-day defaults and future-date validation, plus
the focused fixture UI test that opens the final Cleanup group and verifies its fields, actions, and three separate
confirmation dialogs. The macOS target built for testing and the shared client also built successfully for the iOS
Simulator. Persistence tests verify exclusive cutoffs and preservation of rows associated with live torrent ids;
API tests cover Service-local cutoff conversion, audit events, and future-date rejection.
The operator then deployed the updated Service to CA-Desktop and successfully exercised the macOS client through
Xcode against that live installation. The signed, notarized, and stapled 0.4.0/build 7 DMG completed the release
workflow under submission `b55e898b-b73d-4ff0-b3ad-0b3a1563d373`; the copied deployment artifact passed signature,
stapler-ticket, disk-image, Gatekeeper, and checksum verification. Its SHA-256 checksum is
`74e8325562a90bafa9a1a982b881c6d75a92c34166dc88acfb2e0c43e74459c8`.
The 0.4.1/build 8 app-icon update completed the same release workflow on July 29, 2026 under submission
`a53db386-2133-4910-be77-4354fea77089`; the copied deployment artifact passed signature, stapler-ticket, disk-image,
Gatekeeper, and checksum verification. Its SHA-256 checksum is
`acb507af743172642d0440a59e61a46dd5c95bccb1606279ace35e7e57c7f835`. Separate-Mac installation-over-0.4.0
acceptance remains pending.
The 0.5.0/build 9 metadata-admission and recovery update completed the release workflow on August 5, 2026 under
submission `d6626a01-99ce-4569-8814-951caecda675`; the copied artifact passed signature, stapler-ticket, disk-image,
Gatekeeper, and checksum verification. Its SHA-256 checksum is
`c4e85a26bf349146d69f6764d88e3f68e3f2d03569ce002993459c3dddbc09b3`.
The 0.5.1/build 10 native compatibility release retains direct decoding coverage for the optional `serviceBuild`
property because build 9's strict generated schema predates and rejects that added host-status key. All 34 Swift
package tests, the unsigned macOS build, the .NET build, and all 206 .NET tests passed before release. Apple accepted
notarization submission `baffb509-1e96-4d8e-a56e-59a630de1bfe`; the signed and stapled release DMG passed the release
workflow's app and DMG signature, stapler-ticket, disk-image, and Gatekeeper checks. Its SHA-256 checksum is
`51f8704b3a1769b51f29d7f3b611384e888cf02c43a135d488c9458b92965458`.

The August 13 WebUI alignment completed with a successful solution build and all 286 existing tests passing; no WebUI
tests or test infrastructure were added. The operator accepted the rendered current-source WebUI against the
production Service and successfully exercised one settings save and one cleanup operation. The persistent Dick Arm64
release package was reviewed before DMG construction. Apple accepted notarization submission
`8bd817c5-861a-4c14-9dbc-58304c026461`; the final stapled combined Service/WebUI and native-UI DMG passed signature,
entitlement, architecture, Gatekeeper, disk-image, mounted-checksum, required-content, and machine-local connection-file
exclusion checks. Its SHA-256 checksum is
`7d0e3844988ee1d74dde0e1ce9db7d4d4c668460dc1bd405db191242b756b746`. Production installation remains an operator
action for the approved deployment window rather than an incomplete coding or release-verification step.

The August 20 payload-stale rotation cutover used the signed and notarized `0.8.0`/build `15` Dick Arm64 release.
Copied production databases at intermediate and final checkpoints passed SQLite integrity validation at migration 22.
The final copy contained 21 successful download yields across 15 torrents, all between 45.001 and 45.018 minutes for
the configured 45-minute interval. Six torrents returned from the automatic-retry tail and later yielded again; every
yield named a replacement, no rotation failure or late-progress cancellation was logged, and nine downloads completed
for 19.53 GiB. Ninety ordinary metadata yields continued during the same load. Seven priority magnets each recorded
two protected requeues and one final expiry, proving the configured three-attempt lifecycle. Operator cleanup left
zero live torrents and 192 retained history records.

The same audit observed 197 slow tracker-announcement operations but only one slow synchronization-gate wait of two
seconds. Tracker recovery therefore remains a documented improvement option rather than a payload-rotation acceptance
failure. Final Slice 6 verification passed with a zero-warning solution build, all 360 .NET tests including OpenAPI
synchronization, and all 36 shared Apple-client tests.

## Testing Rules

- use real SQLite-backed tests for persistence behavior
- keep deterministic coverage for engine-adapter and runtime-policy logic where possible
- preserve regression coverage around callback timing, restart recovery, and history updates
- validate implementation at the relevant layer instead of relying on one large end-to-end path

## Operational Verification

Normal documentation cleanup work should at least re-run:

```bash
dotnet build TorrentCore.sln
dotnet test TorrentCore.sln
```

If a docs-only change ever coincides with config or script changes, verify those command surfaces separately.

Deployment-script tests run without launchd, real ports, or installed runtimes (launchctl, lsof, pgrep, and ps are
stubbed):

```bash
python3 -m unittest tests/test_guided_install.py tests/test_launch_agent_ownership.py tests/test_webui2_deploy.py \
  tests/test_webui2_intel_scripts.py
```

## Slice 6 History Evidence Verification (2026-10-25)

Five selected C# cases passed: three disposable SQLite evidence/filter/preservation cases, one disposable SQLite
malformed-evidence/persistent-error case, and the existing OpenAPI contract case using a temporary fake-engine host.
The preservation cases also verify that requests without the evidence opt-in omit the added list/detail/filter-options
JSON members, protecting older strict Native decoders. Three in-memory Swift cases passed for the list opt-in/reason
query, filter-options opt-in, and typed evidence validation. These are local tests, not CA-Server functional tests.

The WebUI2 Host build and unsigned Native macOS/test-target compilation passed. The existing Native export contract
was updated for the appended evidence fields; its application-hosted test was compiled but not launched. Existing
WebAssembly Server dependency warnings remain. No installed Service or client was started. The operator judged the
supplied CA-Server rejection/alternate scenario sufficient to begin Slice 6; the new History rendering, filtering,
selection, copy, and Downloads exports still require live UI acceptance.
