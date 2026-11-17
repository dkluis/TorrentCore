#region

using System.Collections.Concurrent;
using System.Net;
using System.Text.Json;
using Microsoft.Extensions.Options;
using MonoTorrent;
using MonoTorrent.Client;
using TorrentCore.Contracts.History;
using TorrentCore.Contracts.Torrents;
using TorrentCore.Core.Diagnostics;
using TorrentCore.Core.Torrents;
using TorrentCore.Service.Application;
using TorrentCore.Service.Callbacks;
using TorrentCore.Service.Configuration;
using TorrentCore.Service.Infrastructure;
using ContractTorrentState = TorrentCore.Contracts.Torrents.TorrentState;

#endregion

namespace TorrentCore.Service.Engine;

public sealed class MonoTorrentEngineAdapter(ITorrentStateStore torrentStateStore,
    IActivityLogService activityLogService, ITorrentCompletionCallbackProcessor completionCallbackProcessor,
    ITorrentHistoryService torrentHistoryService,
    ITorrentCompletionFinalizationChecker finalizationChecker, ResolvedTorrentCoreServicePaths servicePaths,
    TorrentCompletionFinalizationProbeCoordinator finalizationProbeCoordinator,
    TorrentManagerStopCoordinator managerStopCoordinator,
    TorrentMetadataResetCoordinator metadataResetCoordinator,
    IOptions<TorrentCoreServiceOptions> serviceOptions, IRuntimeSettingsService runtimeSettingsService,
    AppliedEngineSettingsState appliedEngineSettingsState, ServiceInstanceContext serviceInstanceContext,
    ITorrentRemovalCleanupScheduler torrentRemovalCleanupScheduler,
    RuntimeOperationDurationDiagnostics durationDiagnostics,
    TorrentExecutionGate executionGate,
    TorrentPayloadRejectionCoordinator? payloadRejections = null) : ITorrentEngineAdapter, IMonoTorrentLifecycle, IHostedService,
    IAsyncDisposable
{
    private static readonly TimeSpan ConnectionActivitySummaryInterval = TimeSpan.FromMinutes(1);
    private static readonly TimeSpan MetadataResetRecreateRetryDelay = TimeSpan.FromSeconds(5);
    private static readonly TimeSpan RecoveryTrackerAnnounceTimeout = TimeSpan.FromSeconds(10);
    // Rates and peer counts are shown live from the engine; the stored copy only needs to stay roughly current.
    private static readonly TimeSpan LiveTransferValuesPersistInterval = TimeSpan.FromMinutes(1);
    private static readonly System.Reflection.PropertyInfo[] DurableSnapshotProperties = typeof(TorrentSnapshot)
        .GetProperties(System.Reflection.BindingFlags.Public | System.Reflection.BindingFlags.Instance)
        .Where(property => property.CanRead && property.GetIndexParameters().Length == 0 &&
                           property.Name is not (nameof(TorrentSnapshot.LastActivityAtUtc) or
                               nameof(TorrentSnapshot.DownloadRateBytesPerSecond) or
                               nameof(TorrentSnapshot.UploadRateBytesPerSecond) or
                               nameof(TorrentSnapshot.ConnectedPeerCount)))
        .ToArray();
    private readonly ConnectionActivitySummaryTracker                          _connectionActivitySummaries = new();
    private readonly ConcurrentDictionary<Guid, int>                          _downloadRecoveryAttemptCounts = new();
    private readonly ConcurrentDictionary<Guid, TorrentDownloadRecoveryState> _downloadRecoveryStates = new();
    private readonly SemaphoreSlim                                            _gate = new(1, 1);
    private readonly SemaphoreSlim                                            _lifecycleGate = new(1, 1);
    private readonly ConcurrentDictionary<Guid, TorrentManager>               _managers = new();
    private readonly ConcurrentDictionary<Guid, int>                          _metadataRecoveryAttemptCounts = new();
    private readonly ConcurrentDictionary<Guid, TorrentMetadataRecoveryState> _metadataRecoveryStates = new();
    private readonly ConcurrentDictionary<Guid, Task>                         _peerDiscoveryAnnounceTasks = new();
    private readonly HashSet<Guid>                                            _observedTorrentIds = [];
    // Guards only _observedTorrentIds. Never await, call the engine/store, or take another lock while holding it.
    private readonly Lock                                                     _observedTorrentIdsLock = new();
    private readonly ConcurrentDictionary<(Guid TorrentId, string Phase), string> _torrentStepFailureSignatures = new();
    private readonly ConcurrentDictionary<Guid, DateTimeOffset>              _liveTransferValuesPersistedAt = new();
    private readonly AsyncLocal<TickSnapshotCache?>                           _tickSnapshotCache = new();
    private readonly ConcurrentDictionary<Guid, long>                         _observedUploadedSessionBytes = new();
    private readonly ConcurrentDictionary<TorrentManager, Guid>               _torrentIdsByManager = new();
    private readonly TorrentCoreServiceOptions                                _serviceOptions = serviceOptions.Value;
    private readonly SemaphoreSlim                                            _synchronizationGate = new(1, 1);
    private          CancellationTokenSource                                  _backgroundOperationCts = new();
    private          int                                                      _disposeState;
    private          ClientEngine?                                            _engine;
    private          bool                                                     _engineReleaseFailed;
    private          bool                                                     _initialized;
    private          string?                                                  _lastLifecycleFailureSignature;
    private          TorrentEngineRecoveryResult?                             _lastRecoveryResult;
    private          bool                                                     _recovered;

    internal bool IsInitialized => _initialized;
    internal bool HasEngineInstance => _engine is not null;
    internal int ManagedTorrentCount => _managers.Count;

    public async ValueTask DisposeAsync()
    {
        if (Interlocked.Exchange(ref _disposeState, 1) == 1)
        {
            return;
        }

        await SuspendAsync(MonoTorrentSuspensionReason.ServiceShutdown, CancellationToken.None);

        _gate.Dispose();
        _lifecycleGate.Dispose();
        _synchronizationGate.Dispose();
        _backgroundOperationCts.Dispose();
    }

    public async Task StartAsync(CancellationToken cancellationToken)
    {
        if (_serviceOptions.EngineMode != TorrentEngineMode.MonoTorrent)
        {
            return;
        }

        using var executionLease = executionGate.TryAcquire();
        if (executionLease is null)
        {
            return;
        }

        await ActivateAsync(cancellationToken);
    }

    public async Task StopAsync(CancellationToken cancellationToken)
    {
        if (Volatile.Read(ref _disposeState) != 0)
        {
            return;
        }

        await SuspendAsync(MonoTorrentSuspensionReason.ServiceShutdown, cancellationToken);
    }

    public Task<int> GetTorrentCountAsync(CancellationToken cancellationToken)
    {
        return torrentStateStore.CountAsync(cancellationToken);
    }

    public async Task<TorrentEngineRecoveryResult> RecoverAsync(CancellationToken cancellationToken)
    {
        using var executionLease = executionGate.TryAcquire();
        if (executionLease is null)
        {
            var persistedCount = await torrentStateStore.CountAsync(cancellationToken);
            return new TorrentEngineRecoveryResult
            {
                RecoveredTorrentCount = persistedCount,
                NormalizedTorrentCount = 0,
                CompletedAtUtc = DateTimeOffset.UtcNow,
                Changes = [],
            };
        }

        return await ActivateAsync(cancellationToken);
    }

    public async Task<TorrentEngineRecoveryResult> ActivateAsync(CancellationToken cancellationToken)
    {
        if (_serviceOptions.EngineMode != TorrentEngineMode.MonoTorrent)
        {
            throw new InvalidOperationException(
                "MonoTorrent lifecycle cannot activate when EngineMode is not MonoTorrent."
            );
        }

        await _lifecycleGate.WaitAsync(cancellationToken);
        try
        {
            if (_engineReleaseFailed)
            {
                var cleanupResult = await SuspendCoreAsync(
                    MonoTorrentSuspensionReason.VpnEgressNotValidated,
                    CancellationToken.None
                );
                if (!cleanupResult.EngineReleased)
                {
                    throw new InvalidOperationException(
                        "The previous MonoTorrent engine instance could not be released."
                    );
                }
            }

            if (_recovered && _lastRecoveryResult is not null)
            {
                return _lastRecoveryResult;
            }

            RenewBackgroundOperationCancellation();
            try
            {
                await EnsureInitializedAsync(cancellationToken);
                var recoveryResult = await RecoverCoreAsync(cancellationToken);
                _lastLifecycleFailureSignature = null;
                return recoveryResult;
            }
            catch (Exception exception)
            {
                await SuspendCoreAsync(
                    MonoTorrentSuspensionReason.VpnEgressNotValidated,
                    CancellationToken.None,
                    activationFailure: exception
                );
                throw;
            }
        }
        finally
        {
            _lifecycleGate.Release();
        }
    }

    public async Task<MonoTorrentSuspensionResult> SuspendAsync(
        MonoTorrentSuspensionReason reason,
        CancellationToken cancellationToken)
    {
        if (_serviceOptions.EngineMode != TorrentEngineMode.MonoTorrent)
        {
            return new MonoTorrentSuspensionResult(false, true, [], DateTimeOffset.UtcNow);
        }

        await executionGate.CloseAsync(cancellationToken);
        await _lifecycleGate.WaitAsync(cancellationToken);
        try
        {
            return await SuspendCoreAsync(reason, CancellationToken.None);
        }
        finally
        {
            _lifecycleGate.Release();
        }
    }

    private async Task<TorrentEngineRecoveryResult> RecoverCoreAsync(CancellationToken cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        var                          snapshots      = Array.Empty<TorrentSnapshot>();
        var                          changes        = new List<TorrentRecoveryChange>();
        var                          now            = DateTimeOffset.UtcNow;
        var                          runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
        TorrentEngineRecoveryResult? recoveryResult = null;

        await _gate.WaitAsync(cancellationToken);

        try
        {
            if (_recovered && _lastRecoveryResult is not null)
            {
                return _lastRecoveryResult;
            }

            snapshots = (await torrentStateStore.ListAsync(cancellationToken)).ToArray();

            foreach (var snapshot in snapshots)
            {
                try
                {
                    var manager         = await AddOrGetManagerAsync(snapshot, cancellationToken);
                    var updatedSnapshot = CreateUpdatedSnapshot(
                        snapshot, manager, now, preserveActiveDownloadAttemptWhenStopped: true);
                    var previousState   = snapshot.State;
                    TorrentCompletionFinalizationCheckResult? finalizationResult = null;
                    var observedFiles = GetObservedFilePaths(manager);
                    if (manager.HasMetadata && LooksTransferComplete(updatedSnapshot))
                    {
                        finalizationProbeCoordinator.TryTakeCompletedOrSchedule(
                            updatedSnapshot,
                            runtimeSettings,
                            observedFiles,
                            out finalizationResult
                        );
                    }

                    if (ShouldPreservePersistedCompletion(snapshot, manager))
                    {
                        updatedSnapshot = CreateRecoveredCompletedSnapshot(snapshot, updatedSnapshot, now);
                    }
                    else
                    {
                        updatedSnapshot = NormalizeCompletedErrorIfPayloadVisible(
                            updatedSnapshot,
                            finalizationResult,
                            now
                        );
                    }

                    if (ShouldStartOnRecovery(snapshot))
                    {
                        if (updatedSnapshot.State != ContractTorrentState.Completed &&
                            updatedSnapshot.State != ContractTorrentState.Paused    &&
                            updatedSnapshot.State != ContractTorrentState.Error)
                        {
                            updatedSnapshot = CreateQueuedSnapshot(
                                updatedSnapshot, now, preserveDownloadAttempt: true);
                        }
                    }

                    if (updatedSnapshot.State == ContractTorrentState.Seeding)
                    {
                        var seedingPolicyResult = await ApplySeedingPolicyIfNeededAsync(
                            updatedSnapshot,
                            manager,
                            now,
                            cancellationToken,
                            finalizationResult
                        );
                        updatedSnapshot = seedingPolicyResult.Snapshot;
                    }

                    await SaveSnapshotAsync(updatedSnapshot, cancellationToken, observeHistory: false, baseline: snapshot);
                    await torrentHistoryService.ObserveSnapshotAsync(updatedSnapshot, cancellationToken);

                    if (previousState != updatedSnapshot.State)
                    {
                        changes.Add(
                            new TorrentRecoveryChange
                            {
                                TorrentId     = snapshot.TorrentId,
                                Name          = snapshot.Name,
                                PreviousState = previousState,
                                CurrentState  = updatedSnapshot.State,
                            }
                        );
                    }
                }
                catch (Exception exception)
                {
                    var previousState = snapshot.State;
                    snapshot.State             = ContractTorrentState.Error;
                    snapshot.ErrorMessage      = exception.Message;
                    snapshot.LastActivityAtUtc = now;
                    await torrentStateStore.UpdateAsync(snapshot, cancellationToken);
                    await torrentHistoryService.ObserveSnapshotAsync(snapshot, cancellationToken);

                    changes.Add(
                        new TorrentRecoveryChange
                        {
                            TorrentId     = snapshot.TorrentId,
                            Name          = snapshot.Name,
                            PreviousState = previousState,
                            CurrentState  = ContractTorrentState.Error,
                        }
                    );
                }
            }

            _recovered = true;
            recoveryResult = new TorrentEngineRecoveryResult
            {
                RecoveredTorrentCount  = snapshots.Length,
                NormalizedTorrentCount = changes.Count,
                CompletedAtUtc         = now,
                Changes                = changes,
            };
            _lastRecoveryResult = recoveryResult;
        }
        finally
        {
            _gate.Release();
        }

        await SynchronizeWithoutAutomaticRecoveryAsync(cancellationToken);
        return recoveryResult!;
    }

    public async Task SynchronizeAsync(CancellationToken cancellationToken)
    {
        if (payloadRejections is not null) { await payloadRejections.ReconcileRemovedAsync(cancellationToken); }
        using var executionLease = executionGate.TryAcquire();
        if (executionLease is null)
        {
            return;
        }

        await SynchronizeInternalAsync(cancellationToken, includeAutomaticRecovery: true);
    }

    private async Task SynchronizeWithoutAutomaticRecoveryAsync(CancellationToken cancellationToken)
    {
        await SynchronizeInternalAsync(cancellationToken, includeAutomaticRecovery: false);
    }

    private async Task SynchronizeInternalAsync(CancellationToken cancellationToken, bool includeAutomaticRecovery)
    {
        List<PendingCallbackWork> pendingCallbackWork;

        var gateWaitStopwatch = System.Diagnostics.Stopwatch.StartNew();
        await _synchronizationGate.WaitAsync(cancellationToken);
        gateWaitStopwatch.Stop();
        await durationDiagnostics.RecordIfSlowAsync(
            "engine",
            "synchronization_gate_wait",
            gateWaitStopwatch.Elapsed,
            RuntimeOperationDurationDiagnostics.GateWaitSlowThreshold,
            "acquired"
        );

        var synchronizationStopwatch = System.Diagnostics.Stopwatch.StartNew();
        var synchronizationOutcome = "succeeded";
        try
        {
            pendingCallbackWork =
                    await SynchronizeCoreAsync(cancellationToken, includeAutomaticRecovery);
        }
        catch
        {
            synchronizationOutcome = "failed";
            throw;
        }
        finally
        {
            _synchronizationGate.Release();
            synchronizationStopwatch.Stop();
            await durationDiagnostics.RecordIfSlowAsync(
                "engine",
                "serialized_synchronization",
                synchronizationStopwatch.Elapsed,
                RuntimeOperationDurationDiagnostics.SynchronizationSlowThreshold,
                synchronizationOutcome
            );
        }

        await ProcessPendingCallbacksAsync(pendingCallbackWork, cancellationToken);
    }

    public async Task<IReadOnlyList<TorrentSummaryDto>> GetTorrentsAsync(CancellationToken cancellationToken)
    {
        var torrents        = await GetProjectedSnapshotsAsync(cancellationToken);
        var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
        var diagnostics     = TorrentQueueDiagnostics.Create(torrents, runtimeSettings);
        return torrents.Select(snapshot => MapSummary(snapshot, diagnostics[snapshot.TorrentId])).ToArray();
    }

    public async Task<TorrentDetailDto> GetTorrentAsync(Guid torrentId, CancellationToken cancellationToken)
    {
        var torrents         = await GetProjectedSnapshotsAsync(cancellationToken);
        var torrent          = torrents.SingleOrDefault(snapshot => snapshot.TorrentId == torrentId);
        var runtimeSettings  = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
        var queueDiagnostics = TorrentQueueDiagnostics.Create(torrents, runtimeSettings);
        var manager          = TryGetManager(torrentId);

        return torrent is null ?
                throw new ServiceOperationException(
                    "torrent_not_found", $"Torrent '{torrentId}' was not found.", StatusCodes.Status404NotFound,
                    nameof(torrentId)
                ) : MapDetail(
                    torrent, queueDiagnostics[torrent.TorrentId], runtimeSettings, manager
                );
    }

    public async Task<IReadOnlyList<TorrentPeerDto>> GetTorrentPeersAsync(Guid torrentId,
        CancellationToken                                                      cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        var (_, manager) = await GetRequiredManagedTorrentAsync(torrentId, cancellationToken);
        var peers = await manager.GetPeersAsync();

        return peers
              .Select(
                   peer => new TorrentPeerDto
                   {
                       Endpoint = peer.Uri.ToString(),
                       Client = peer.ClientApp.ToString(),
                       Direction = peer.ConnectionDirection.ToString(),
                       IsConnected = peer.IsConnected,
                       IsSeeder = peer.IsSeeder,
                       DownloadRateBytesPerSecond = peer.Monitor.DownloadRate,
                       UploadRateBytesPerSecond = peer.Monitor.UploadRate,
                       DownloadedBytes = peer.Monitor.DataBytesReceived,
                       UploadedBytes = peer.Monitor.DataBytesSent,
                       Encryption = peer.EncryptionType.ToString(),
                   }
               )
              .OrderByDescending(peer => peer.DownloadRateBytesPerSecond)
              .ThenByDescending(peer => peer.UploadRateBytesPerSecond)
              .ThenBy(peer => peer.Endpoint, StringComparer.OrdinalIgnoreCase)
              .ToArray();
    }

    public async Task<IReadOnlyList<TorrentTrackerDto>> GetTorrentTrackersAsync(Guid torrentId,
        CancellationToken                                                         cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        var (_, manager) = await GetRequiredManagedTorrentAsync(torrentId, cancellationToken);
        var tiers = manager.TrackerManager?.Tiers;
        if (tiers is null || tiers.Count == 0)
        {
            return Array.Empty<TorrentTrackerDto>();
        }

        var trackers = new List<TorrentTrackerDto>();

        for (var tierIndex = 0; tierIndex < tiers.Count; tierIndex++)
        {
            var tier = tiers[tierIndex];

            for (var trackerIndex = 0; trackerIndex < tier.Trackers.Count; trackerIndex++)
            {
                var tracker = tier.Trackers[trackerIndex];
                var concreteTracker = tracker as MonoTorrent.Trackers.Tracker;

                trackers.Add(
                    new TorrentTrackerDto
                    {
                        TierNumber = tierIndex + 1,
                        TrackerNumber = trackerIndex + 1,
                        IsActive = ReferenceEquals(tier.ActiveTracker, tracker),
                        Status = tracker.Status.ToString(),
                        CanAnnounce = concreteTracker?.CanAnnounce,
                        CanScrape = tracker.CanScrape,
                        TimeSinceLastAnnounceSeconds = (long) Math.Max(0, tier.TimeSinceLastAnnounce.TotalSeconds),
                        LastAnnounceSucceeded = tier.LastAnnounceSucceeded,
                        TimeSinceLastScrapeSeconds = (long) Math.Max(0, tier.TimeSinceLastScrape.TotalSeconds),
                        LastScrapeSucceeded = tier.LastScrapeSucceeded,
                        FailureMessage = string.IsNullOrWhiteSpace(tracker.FailureMessage) ? null : tracker.FailureMessage,
                        WarningMessage = string.IsNullOrWhiteSpace(tracker.WarningMessage) ? null : tracker.WarningMessage,
                    }
                );
            }
        }

        return trackers
              .OrderBy(row => row.TierNumber)
              .ThenBy(row => row.TrackerNumber)
              .ToArray();
    }

    public async Task<TorrentDetailDto> AddMagnetAsync(AddMagnetRequest request,
        ResolvedTorrentCategorySelection categorySelection, CancellationToken cancellationToken)
    {
        var magnet = ParseMagnet(request.MagnetUri);
        var infoHash = magnet.InfoHashes.V1OrV2.ToHex().ToUpperInvariant();
        if (payloadRejections is not null) { await payloadRejections.EnsureAdmissionAllowedAsync(infoHash, cancellationToken); }
        if (await torrentStateStore.ExistsByInfoHashAsync(infoHash, cancellationToken))
        {
            throw new ServiceOperationException(
                "duplicate_magnet", "A torrent with the same info hash already exists on this host.",
                StatusCodes.Status409Conflict, nameof(request.MagnetUri)
            );
        }

        using var executionLease = executionGate.TryAcquire();
        if (executionLease is null)
        {
            return await AddPersistenceOnlyMagnetAsync(
                request,
                categorySelection,
                magnet,
                infoHash,
                cancellationToken
            );
        }

        await EnsureInitializedAsync(cancellationToken);

        if (!_recovered)
        {
            await RecoverAsync(cancellationToken);
        }

        var now       = DateTimeOffset.UtcNow;
        var manager = await MeasureMonoTorrentOperationAsync(
            "engine_add_magnet",
            null,
            string.IsNullOrWhiteSpace(magnet.Name) ? null : magnet.Name,
            async () => await _engine!.AddAsync(
                magnet,
                categorySelection.DownloadRootPath,
                CreateTorrentSettings(appliedEngineSettingsState.EngineAllowPeerExchange)
            )
        );
        var torrentId = Guid.NewGuid();
        var registered = false;
        TorrentSnapshot snapshot;
        try
        {
            RegisterManager(torrentId, manager);
            var persistedSavePath = MonoTorrentSavePathNormalizer.Normalize(
                manager.SavePath, string.IsNullOrWhiteSpace(magnet.Name) ? null : magnet.Name
            );

            snapshot = new TorrentSnapshot
            {
                TorrentId = torrentId,
                Name = string.IsNullOrWhiteSpace(magnet.Name) ? $"Magnet {infoHash[..8]}" : magnet.Name,
                CategoryKey = categorySelection.CategoryKey,
                CompletionCallbackLabel = categorySelection.CompletionCallbackLabel,
                InvokeCompletionCallback = categorySelection.InvokeCompletionCallback,
                CompletionCallbackState = null,
                CompletionCallbackPendingSinceUtc = null,
                CompletionCallbackInvokedAtUtc = null,
                CompletionCallbackLastError = null,
                CompletionCallbackFeedbackReceivedAtUtc = null,
                CompletionCallbackFeedbackJson = null,
                State = ContractTorrentState.Queued,
                DesiredState = TorrentDesiredState.Runnable,
                MagnetUri = request.MagnetUri.Trim(),
                InfoHash = infoHash,
                DownloadRootPath = categorySelection.DownloadRootPath,
                SavePath = persistedSavePath,
                ProgressPercent = 0,
                DownloadedBytes = 0,
                UploadedBytes = 0,
                TotalBytes = magnet.Size,
                DownloadRateBytesPerSecond = 0,
                UploadRateBytesPerSecond = 0,
                TrackerCount = CountTrackers(manager),
                ConnectedPeerCount = manager.OpenConnections,
                AddedAtUtc = now,
                LastActivityAtUtc = now,
            };

            snapshot = CreateUpdatedSnapshot(snapshot, manager, now);

            // Insert and registration happen under the synchronization gate so an operator Remove can never observe
            // the record without its manager.
            await _synchronizationGate.WaitAsync(cancellationToken);
            try
            {
                await torrentStateStore.InsertAsync(snapshot, cancellationToken);
                await _gate.WaitAsync(CancellationToken.None);
                try
                {
                    _managers[snapshot.TorrentId] = manager;
                    registered = true;
                }
                finally
                {
                    _gate.Release();
                }

                await ReconcileRuntimeQueueAsync(cancellationToken);
            }
            finally
            {
                _synchronizationGate.Release();
            }
        }
        catch (Exception exception) when (!registered)
        {
            await ReleaseUnregisteredManagerAsync(torrentId, manager, exception);
            throw;
        }

        var persistedSnapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? snapshot;
        return MapDetail(persistedSnapshot, new TorrentQueueDiagnostic(null, null), null);
    }

    private async Task<TorrentDetailDto> AddPersistenceOnlyMagnetAsync(
        AddMagnetRequest request,
        ResolvedTorrentCategorySelection categorySelection,
        MagnetLink magnet,
        string infoHash,
        CancellationToken cancellationToken)
    {
        var now = DateTimeOffset.UtcNow;
        var name = string.IsNullOrWhiteSpace(magnet.Name) ? $"Magnet {infoHash[..8]}" : magnet.Name;
        var snapshot = new TorrentSnapshot
        {
            TorrentId = Guid.NewGuid(),
            Name = name,
            CategoryKey = categorySelection.CategoryKey,
            CompletionCallbackLabel = categorySelection.CompletionCallbackLabel,
            InvokeCompletionCallback = categorySelection.InvokeCompletionCallback,
            CompletionCallbackState = null,
            CompletionCallbackPendingSinceUtc = null,
            CompletionCallbackInvokedAtUtc = null,
            CompletionCallbackLastError = null,
            CompletionCallbackFeedbackReceivedAtUtc = null,
            CompletionCallbackFeedbackJson = null,
            State = ContractTorrentState.Queued,
            DesiredState = TorrentDesiredState.Runnable,
            MagnetUri = request.MagnetUri.Trim(),
            InfoHash = infoHash,
            DownloadRootPath = categorySelection.DownloadRootPath,
            SavePath = Path.GetFullPath(
                Path.Combine(categorySelection.DownloadRootPath, SanitizePathSegment(name))
            ),
            ProgressPercent = 0,
            DownloadedBytes = 0,
            UploadedBytes = 0,
            TotalBytes = magnet.Size,
            DownloadRateBytesPerSecond = 0,
            UploadRateBytesPerSecond = 0,
            TrackerCount = 0,
            ConnectedPeerCount = 0,
            AddedAtUtc = now,
            LastActivityAtUtc = now,
        };

        await torrentStateStore.InsertAsync(snapshot, cancellationToken);
        return MapDetail(snapshot, new TorrentQueueDiagnostic(null, null), null);
    }

    private async Task ReleaseUnregisteredManagerAsync(Guid torrentId, TorrentManager manager, Exception addFailure)
    {
        // The engine accepted the magnet but TorrentCore never recorded it; remove it so the same magnet can be added again.
        try
        {
            await RemoveManagedTorrentAsync(torrentId, manager, CancellationToken.None);
        }
        catch (Exception cleanupException)
        {
            var rejected = addFailure is TorrentCore.Core.History.TorrentPayloadRejectedException;
            try
            {
                await activityLogService.TryWriteActivityLogAsync(new()
                {
                    Level = ActivityLogLevel.Error,
                    Category = "torrent",
                    EventType = rejected
                        ? "torrent.payload_rejection.admission_cleanup_failed"
                        : "torrent.add.engine_cleanup_failed",
                    Message = (rejected
                                  ? "Rejected unstarted manager cleanup needs review: "
                                  : "Failed magnet add left an engine manager that could not be released: ") +
                              cleanupException.Message,
                    TorrentId = torrentId,
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(new
                    {
                        AddError = addFailure.Message,
                        AddExceptionType = addFailure.GetType().FullName,
                        CleanupExceptionType = cleanupException.GetType().FullName,
                    }),
                }, CancellationToken.None);
            }
            catch (Exception)
            {
                // The add failure is still reported to the caller; a failed audit write must not replace it.
            }
        }
    }

    private static MagnetLink ParseMagnet(string magnetUri)
    {
        try
        {
            return MagnetLink.Parse(magnetUri.Trim());
        }
        catch (Exception)
        {
            throw new ServiceOperationException(
                "invalid_magnet",
                "MagnetUri must be a valid magnet URI.",
                StatusCodes.Status400BadRequest,
                nameof(AddMagnetRequest.MagnetUri)
            );
        }
    }

    private static string SanitizePathSegment(string value)
    {
        var invalidCharacters = Path.GetInvalidFileNameChars();
        var sanitized = new string(
            value.Select(character => invalidCharacters.Contains(character) ? '_' : character).ToArray()
        ).Trim();
        return string.IsNullOrWhiteSpace(sanitized) || sanitized is "." or ".." ? "torrent" : sanitized;
    }

    public async Task<TorrentActionResultDto> PauseAsync(Guid torrentId, CancellationToken cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        var (snapshot, manager) = await GetRequiredManagedTorrentAsync(torrentId, cancellationToken);

        if (!CanPause(snapshot.State))
        {
            throw new ServiceOperationException(
                "invalid_state", $"Torrent '{snapshot.Name}' cannot be paused while in state '{snapshot.State}'.",
                StatusCodes.Status409Conflict, nameof(torrentId)
            );
        }

        await _synchronizationGate.WaitAsync(cancellationToken);
        try
        {
            ThrowIfAutomaticMetadataResetRunning(torrentId);
            finalizationProbeCoordinator.Remove(torrentId);
            var currentSnapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? snapshot;
            var now             = DateTimeOffset.UtcNow;
            var updatedSnapshot = CreatePausedSnapshot(CreateUpdatedSnapshot(currentSnapshot, manager, now), now);
            updatedSnapshot.MetadataResolutionAttemptStartedAtUtc = null;
            await SaveSnapshotAsync(updatedSnapshot, cancellationToken, operatorAction: true, baseline: currentSnapshot);

            await SynchronizeCoreAsync(cancellationToken, includeAutomaticRecovery: false);

            return new TorrentActionResultDto
            {
                TorrentId      = torrentId,
                Action         = "pause",
                State          = updatedSnapshot.State,
                ProcessedAtUtc = now,
                DataDeleted    = false,
            };
        }
        finally
        {
            _synchronizationGate.Release();
        }
    }

    public async Task<TorrentActionResultDto> ResumeAsync(Guid torrentId, CancellationToken cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        var (snapshot, manager) = await GetRequiredManagedTorrentAsync(torrentId, cancellationToken);

        if (!CanResume(snapshot.State))
        {
            throw new ServiceOperationException(
                "invalid_state", $"Torrent '{snapshot.Name}' cannot be resumed while in state '{snapshot.State}'.",
                StatusCodes.Status409Conflict, nameof(torrentId)
            );
        }

        await _synchronizationGate.WaitAsync(cancellationToken);
        try
        {
            ThrowIfAutomaticMetadataResetRunning(torrentId);
            var now             = DateTimeOffset.UtcNow;
            var currentSnapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? snapshot;
            TorrentSnapshot queuedSnapshot;
            if (currentSnapshot.ProgressPercent < 100)
            {
                var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
                queuedSnapshot = await torrentStateStore.ResumeWithQueueIntentAsync(
                    torrentId, TorrentQueueResumeMode.Normal, now,
                    runtimeSettings.PriorityMetadataAttempts, cancellationToken)
                    ?? throw InvalidQueueState(currentSnapshot, "resume");
            }
            else
            {
                queuedSnapshot = CreateQueuedSnapshot(CreateUpdatedSnapshot(currentSnapshot, manager, now), now);
                queuedSnapshot.ErrorMessage = null;
                await SaveSnapshotAsync(
                    queuedSnapshot, cancellationToken, operatorAction: true, observeHistory: false, baseline: currentSnapshot);
            }
            await torrentHistoryService.ObserveSnapshotAsync(queuedSnapshot, cancellationToken);

            await SynchronizeCoreAsync(cancellationToken, includeAutomaticRecovery: false);

            var updatedSnapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? queuedSnapshot;

            return new TorrentActionResultDto
            {
                TorrentId      = torrentId,
                Action         = "resume",
                State          = updatedSnapshot.State,
                ProcessedAtUtc = now,
                DataDeleted    = false,
            };
        }
        finally
        {
            _synchronizationGate.Release();
        }
    }

    public Task<TorrentActionResultDto> MakeNextAsync(Guid torrentId, CancellationToken cancellationToken)
        => ChangeQueuedIntentAsync(torrentId, "make_next", QueueIntentAction.MakeNext, cancellationToken);

    public Task<TorrentActionResultDto> HoldAsync(Guid torrentId, CancellationToken cancellationToken)
        => ChangeQueuedIntentAsync(torrentId, "hold", QueueIntentAction.Hold, cancellationToken);

    public Task<TorrentActionResultDto> ReleaseHoldAsync(Guid torrentId, CancellationToken cancellationToken)
        => ChangeQueuedIntentAsync(torrentId, "release_hold", QueueIntentAction.ReleaseHold, cancellationToken);

    public Task<TorrentActionResultDto> ResumeNextAsync(Guid torrentId, CancellationToken cancellationToken)
        => ResumeWithQueueIntentAsync(torrentId, "resume_next", TorrentQueueResumeMode.Priority, cancellationToken);

    public Task<TorrentActionResultDto> ResumeOnHoldAsync(Guid torrentId, CancellationToken cancellationToken)
        => ResumeWithQueueIntentAsync(torrentId, "resume_on_hold", TorrentQueueResumeMode.Hold, cancellationToken);

    private async Task<TorrentActionResultDto> ChangeQueuedIntentAsync(Guid torrentId, string action,
        QueueIntentAction queueAction, CancellationToken cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        var (snapshot, _) = await GetRequiredManagedTorrentAsync(torrentId, cancellationToken);
        var capabilities = TorrentQueuePolicy.GetCapabilities(snapshot);
        var allowed = queueAction switch
        {
            QueueIntentAction.MakeNext => capabilities.CanMakeNext,
            QueueIntentAction.Hold => capabilities.CanHold,
            QueueIntentAction.ReleaseHold => capabilities.CanReleaseHold,
            _ => false,
        };
        if (!allowed)
        {
            throw InvalidQueueState(snapshot, action);
        }

        await _synchronizationGate.WaitAsync(cancellationToken);
        try
        {
            var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
            var changed = queueAction switch
            {
                QueueIntentAction.MakeNext => await torrentStateStore.AssignNextPriorityQueueOrderAsync(
                    torrentId, runtimeSettings.PriorityMetadataAttempts, cancellationToken) is not null,
                QueueIntentAction.Hold => await torrentStateStore.SetQueueHeldAsync(
                    torrentId, true, cancellationToken),
                QueueIntentAction.ReleaseHold => await torrentStateStore.SetQueueHeldAsync(
                    torrentId, false, cancellationToken),
                _ => false,
            };
            if (!changed)
            {
                throw InvalidQueueState(snapshot, action);
            }

            if (await torrentStateStore.GetAsync(torrentId, cancellationToken) is { } intentChanged)
            {
                await SaveSnapshotAsync(
                    intentChanged, cancellationToken, operatorAction: true, observeHistory: false, baseline: intentChanged.Clone());
            }

            await SynchronizeCoreAsync(cancellationToken, includeAutomaticRecovery: false);
            var updated = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? snapshot;
            await torrentHistoryService.ObserveSnapshotAsync(updated, cancellationToken);
            return CreateQueueActionResult(updated, action, DateTimeOffset.UtcNow);
        }
        finally
        {
            _synchronizationGate.Release();
        }
    }

    private async Task<TorrentActionResultDto> ResumeWithQueueIntentAsync(Guid torrentId, string action,
        TorrentQueueResumeMode mode, CancellationToken cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        var (snapshot, _) = await GetRequiredManagedTorrentAsync(torrentId, cancellationToken);
        var capabilities = TorrentQueuePolicy.GetCapabilities(snapshot);
        if (mode == TorrentQueueResumeMode.Priority ? !capabilities.CanResumeNext : !capabilities.CanResumeOnHold)
        {
            throw InvalidQueueState(snapshot, action);
        }

        await _synchronizationGate.WaitAsync(cancellationToken);
        try
        {
            ThrowIfAutomaticMetadataResetRunning(torrentId);
            var now = DateTimeOffset.UtcNow;
            var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
            var queued = await torrentStateStore.ResumeWithQueueIntentAsync(
                             torrentId, mode, now, runtimeSettings.PriorityMetadataAttempts, cancellationToken)
                         ?? throw InvalidQueueState(snapshot, action);
            await torrentHistoryService.ObserveSnapshotAsync(queued, cancellationToken);
            await SynchronizeCoreAsync(cancellationToken, includeAutomaticRecovery: false);
            var updated = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? queued;
            return CreateQueueActionResult(updated, action, now);
        }
        finally
        {
            _synchronizationGate.Release();
        }
    }

    private static ServiceOperationException InvalidQueueState(TorrentSnapshot snapshot, string action)
        => new("invalid_state", $"Torrent '{snapshot.Name}' cannot perform '{action}' while in state " +
            $"'{snapshot.State}' with its current queue status.", StatusCodes.Status409Conflict, "torrentId");

    private static TorrentActionResultDto CreateQueueActionResult(TorrentSnapshot snapshot, string action,
        DateTimeOffset processedAtUtc) => new()
    {
        TorrentId = snapshot.TorrentId,
        Action = action,
        State = snapshot.State,
        ProcessedAtUtc = processedAtUtc,
        DataDeleted = false,
    };

    private enum QueueIntentAction
    {
        MakeNext,
        Hold,
        ReleaseHold,
    }

    public async Task<TorrentActionResultDto> RefreshMetadataAsync(Guid torrentId, CancellationToken cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        var (snapshot, manager) = await GetRequiredManagedTorrentAsync(torrentId, cancellationToken);

        if (!CanRefreshMetadata(snapshot.State))
        {
            throw new ServiceOperationException(
                "invalid_state",
                $"Torrent '{snapshot.Name}' cannot refresh metadata while in state '{snapshot.State}'.",
                StatusCodes.Status409Conflict, nameof(torrentId)
            );
        }

        await _synchronizationGate.WaitAsync(cancellationToken);
        try
        {
            ThrowIfAutomaticMetadataResetRunning(torrentId);
            var currentSnapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? snapshot;
            var now             = DateTimeOffset.UtcNow;
            await RequestMetadataDiscoveryRefreshAsync(currentSnapshot, manager, now, "manual", cancellationToken);
            var persistedSnapshot = CreateUpdatedSnapshot(currentSnapshot, manager, now);
            await SaveSnapshotAsync(persistedSnapshot, cancellationToken, operatorAction: true, baseline: currentSnapshot);

            return new TorrentActionResultDto
            {
                TorrentId      = torrentId,
                Action         = "refresh_metadata",
                State          = persistedSnapshot.State,
                ProcessedAtUtc = now,
                DataDeleted    = false,
            };
        }
        finally
        {
            _synchronizationGate.Release();
        }
    }

    public async Task<TorrentActionResultDto> ResetMetadataSessionAsync(Guid torrentId,
        CancellationToken                                                    cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        var (snapshot, manager) = await GetRequiredManagedTorrentAsync(torrentId, cancellationToken);

        if (!CanRefreshMetadata(snapshot.State))
        {
            throw new ServiceOperationException(
                "invalid_state", $"Torrent '{snapshot.Name}' cannot reset metadata while in state '{snapshot.State}'.",
                StatusCodes.Status409Conflict, nameof(torrentId)
            );
        }

        await _synchronizationGate.WaitAsync(cancellationToken);
        try
        {
            ThrowIfAutomaticMetadataResetRunning(torrentId);
            var currentSnapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? snapshot;
            var now             = DateTimeOffset.UtcNow;
            TorrentManager recreatedManager;
            try
            {
                recreatedManager = await ResetMetadataSessionCoreAsync(
                    currentSnapshot, manager, now, "manual", cancellationToken
                );
            }
            catch (MetadataSessionDetachedException exception)
            {
                await MarkMetadataResetDetachedAsync(currentSnapshot, exception.InnerException!);
                throw new ServiceOperationException(
                    "metadata_reset_failed",
                    $"Torrent '{currentSnapshot.Name}' could not be re-added after its metadata session reset. " +
                    "It is now in Error; remove it, or restart the service to retry loading it.",
                    // 409 is a documented response for this action, so both operator UIs show this message.
                    StatusCodes.Status409Conflict,
                    nameof(torrentId));
            }
            await RequestMetadataDiscoveryRefreshAsync(
                currentSnapshot, recreatedManager, now, "manual_reset", cancellationToken
            );
            var persistedSnapshot = CreateUpdatedSnapshot(currentSnapshot, recreatedManager, now);
            await SaveSnapshotAsync(
                persistedSnapshot, cancellationToken, operatorAction: true, observeHistory: false, baseline: currentSnapshot);

            return new TorrentActionResultDto
            {
                TorrentId      = torrentId,
                Action         = "reset_metadata_session",
                State          = persistedSnapshot.State,
                ProcessedAtUtc = now,
                DataDeleted    = false,
            };
        }
        finally
        {
            _synchronizationGate.Release();
        }
    }

    public async Task<TorrentActionResultDto> RetryCompletionCallbackAsync(Guid torrentId,
        CancellationToken                                                       cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        var (snapshot, manager) = await GetRequiredManagedTorrentAsync(torrentId, cancellationToken);

        if (!CanRetryCompletionCallback(snapshot.CompletionCallbackState))
        {
            throw new ServiceOperationException(
                "invalid_callback_state",
                $"Completion callback for torrent '{snapshot.Name}' cannot be retried while in state '{snapshot.CompletionCallbackState?.ToString() ?? "None"}'.",
                StatusCodes.Status409Conflict, nameof(torrentId)
            );
        }

        await _synchronizationGate.WaitAsync(cancellationToken);
        try
        {
            ThrowIfAutomaticMetadataResetRunning(torrentId);
            finalizationProbeCoordinator.Remove(torrentId);
            var currentSnapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? snapshot;
            var now             = DateTimeOffset.UtcNow;
            var updatedSnapshot = CreateUpdatedSnapshot(currentSnapshot, manager, now);
            updatedSnapshot.CompletionCallbackState           = TorrentCompletionCallbackState.PendingFinalization;
            updatedSnapshot.CompletionCallbackPendingSinceUtc = now;
            updatedSnapshot.CompletionCallbackInvokedAtUtc    = null;
            updatedSnapshot.CompletionCallbackLastError       = null;
            await SaveSnapshotAsync(updatedSnapshot, cancellationToken, operatorAction: true, baseline: currentSnapshot);

            await SynchronizeCoreAsync(cancellationToken, includeAutomaticRecovery: false);

            var persistedSnapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken) ?? updatedSnapshot;

            return new TorrentActionResultDto
            {
                TorrentId      = torrentId,
                Action         = "retry_completion_callback",
                State          = persistedSnapshot.State,
                ProcessedAtUtc = now,
                DataDeleted    = false,
            };
        }
        finally
        {
            _synchronizationGate.Release();
        }
    }

    public async Task<TorrentActionResultDto> RemoveAsync(Guid torrentId, RemoveTorrentRequest request,
        CancellationToken                                      cancellationToken)
    {
        using var executionLease = AcquireExecutionLease();
        await GetTorrentWithOptionalManagerAsync(torrentId, cancellationToken);
        var removedAtUtc = DateTimeOffset.UtcNow;
        IReadOnlyList<string> cleanupCandidatePaths;
        string downloadRootPath;
        bool dataDeleted;

        await _synchronizationGate.WaitAsync(cancellationToken);
        try
        {
            ThrowIfAutomaticMetadataResetRunning(torrentId);
            var (snapshot, manager) = await GetTorrentWithOptionalManagerAsync(torrentId, cancellationToken);
            downloadRootPath = snapshot.DownloadRootPath ?? servicePaths.DownloadRootPath;
            if (manager is null)
            {
                // The torrent never loaded into the engine. Incomplete payload files are preallocated by MonoTorrent and
                // cannot be trusted, so they are always deleted; completed payloads are kept.
                dataDeleted = !HasPersistedCompletion(snapshot);
                cleanupCandidatePaths = dataDeleted && !string.IsNullOrWhiteSpace(snapshot.SavePath)
                    ? [Path.GetFullPath(snapshot.SavePath)]
                    : Array.Empty<string>();
                await _gate.WaitAsync(cancellationToken);
                try
                {
                    ForgetTorrentRuntimeState(torrentId, manager: null);
                }
                finally
                {
                    _gate.Release();
                }
            }
            else
            {
                dataDeleted = request.DeleteData;
                cleanupCandidatePaths = dataDeleted ?
                        GetCleanupCandidatePaths(manager)
                            .Concat(string.IsNullOrWhiteSpace(snapshot.SavePath) ? [] : [Path.GetFullPath(snapshot.SavePath)])
                            .Distinct(StringComparer.Ordinal)
                            .ToArray() :
                        Array.Empty<string>();
                await RemoveManagedTorrentAsync(torrentId, manager, cancellationToken);
            }

            await torrentStateStore.DeleteAsync(torrentId, cancellationToken);
            await torrentHistoryService.MarkRemovedAsync(
                snapshot,
                dataDeleted: dataDeleted,
                removalReason: dataDeleted ? "manual_remove_delete_data" : "manual_remove",
                removalKind: dataDeleted
                    ? TorrentRemovalKind.ManualRemovalWithData
                    : TorrentRemovalKind.ManualRemoval,
                removedByCleanupPolicy: false,
                removedAtUtc,
                cancellationToken);
        }
        finally
        {
            _synchronizationGate.Release();
        }

        if (dataDeleted && cleanupCandidatePaths.Count > 0)
        {
            torrentRemovalCleanupScheduler.ScheduleDeleteDataCleanup(
                torrentId,
                downloadRootPath,
                cleanupCandidatePaths
            );
        }

        return new TorrentActionResultDto
        {
            TorrentId      = torrentId,
            Action         = "remove",
            State          = ContractTorrentState.Removed,
            ProcessedAtUtc = removedAtUtc,
            DataDeleted    = dataDeleted,
        };
    }

    private async Task<IReadOnlyList<TorrentSnapshot>> GetProjectedSnapshotsAsync(CancellationToken cancellationToken)
    {
        var persistedSnapshots = await torrentStateStore.ListAsync(cancellationToken);
        if (persistedSnapshots.Count == 0)
        {
            return persistedSnapshots;
        }

        var managers = _managers.ToDictionary();

        if (managers.Count == 0)
        {
            return persistedSnapshots;
        }

        return persistedSnapshots.Select(snapshot
                                          => payloadRejections?.IsBlocked(snapshot.TorrentId) != true && managers.TryGetValue(snapshot.TorrentId, out var manager) ?
                                                  CreateReadProjectedSnapshot(snapshot, manager) : snapshot
                                  )
                                 .ToArray();
    }

    private static IReadOnlyList<string> GetCleanupCandidatePaths(TorrentManager manager)
    {
        var paths = new HashSet<string>(StringComparer.Ordinal);

        foreach (var file in manager.Files)
        {
            AddPath(paths, file.DownloadCompleteFullPath);
            AddPath(paths, file.DownloadIncompleteFullPath);
            AddPath(paths, file.FullPath);
        }

        return paths.ToArray();
    }

    private static void AddPath(ISet<string> paths, string? path)
    {
        if (string.IsNullOrWhiteSpace(path))
        {
            return;
        }

        paths.Add(Path.GetFullPath(path));
    }

    private async Task RemoveManagedTorrentAsync(Guid torrentId, TorrentManager manager,
        CancellationToken cancellationToken)
    {
        await _gate.WaitAsync(cancellationToken);
        try
        {
            await managerStopCoordinator.WaitForPendingAsync(torrentId, cancellationToken);
            await EnsureManagerStoppedAsync(manager, cancellationToken, torrentId);

            await MeasureMonoTorrentOperationAsync(
                "engine_remove_manager",
                torrentId,
                manager.Name,
                async () => await _engine!.RemoveAsync(manager, RemoveMode.CacheDataOnly)
            );

            ForgetTorrentRuntimeState(torrentId, manager);
        }
        finally
        {
            _gate.Release();
        }
    }

    private void ForgetTorrentRuntimeState(Guid torrentId, TorrentManager? manager)
    {
        _managers.TryRemove(torrentId, out _);
        if (manager is not null)
        {
            _torrentIdsByManager.TryRemove(manager, out _);
        }

        ForgetObservedTorrent(torrentId);
        _observedUploadedSessionBytes.TryRemove(torrentId, out _);
        finalizationProbeCoordinator.Remove(torrentId);
        managerStopCoordinator.Remove(torrentId);
        metadataResetCoordinator.Remove(torrentId);
        _downloadRecoveryStates.TryRemove(torrentId, out _);
        _downloadRecoveryAttemptCounts.TryRemove(torrentId, out _);
        _metadataRecoveryStates.TryRemove(torrentId, out _);
        _metadataRecoveryAttemptCounts.TryRemove(torrentId, out _);
        _connectionActivitySummaries.Remove(torrentId);
        _liveTransferValuesPersistedAt.TryRemove(torrentId, out _);
        foreach (var key in _torrentStepFailureSignatures.Keys.Where(key => key.TorrentId == torrentId))
        {
            _torrentStepFailureSignatures.TryRemove(key, out _);
        }
    }

    private void ForgetObservedTorrent(Guid torrentId)
    {
        lock (_observedTorrentIdsLock)
        {
            _observedTorrentIds.Remove(torrentId);
        }
    }

    private async Task<MonoTorrentSuspensionResult> SuspendCoreAsync(
        MonoTorrentSuspensionReason reason,
        CancellationToken cancellationToken,
        Exception? activationFailure = null)
    {
        var engineWasActive = _engine is not null;
        var failures = new List<MonoTorrentSuspensionFailure>();
        if (activationFailure is not null)
        {
            failures.Add(new MonoTorrentSuspensionFailure("activate", activationFailure.Message));
        }

        var timeoutSeconds = _serviceOptions.VpnEgressEngineSuspensionTimeoutSeconds;
        using (var settingsTimeoutCts = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken))
        {
            settingsTimeoutCts.CancelAfter(TimeSpan.FromSeconds(timeoutSeconds));
            try
            {
                var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(settingsTimeoutCts.Token);
                timeoutSeconds = runtimeSettings.VpnEgressEngineSuspensionTimeoutSeconds;
            }
            catch (Exception exception) when (exception is not OperationCanceledException ||
                                              !cancellationToken.IsCancellationRequested)
            {
                failures.Add(new MonoTorrentSuspensionFailure("load_settings", exception.Message));
            }
        }

        using var transitionCts = new CancellationTokenSource(TimeSpan.FromSeconds(timeoutSeconds));
        var transitionToken = transitionCts.Token;
        var transitionDeadline = DateTimeOffset.UtcNow.AddSeconds(timeoutSeconds);
        var synchronizationGateHeld = false;
        var engineGateHeld = false;
        var engineReleased = _engine is null;

        try
        {
            try
            {
                await _synchronizationGate.WaitAsync(transitionToken);
                synchronizationGateHeld = true;
            }
            catch (Exception exception) when (exception is OperationCanceledException or ObjectDisposedException)
            {
                failures.Add(new MonoTorrentSuspensionFailure("drain_synchronization", exception.Message));
            }

            await StopBackgroundOperationsAsync(GetRemainingTimeout(transitionDeadline), failures);
            await FlushManagedSnapshotsForShutdownAsync(transitionToken, failures);

            try
            {
                await _gate.WaitAsync(transitionToken);
                engineGateHeld = true;
            }
            catch (Exception exception) when (exception is OperationCanceledException or ObjectDisposedException)
            {
                failures.Add(new MonoTorrentSuspensionFailure("acquire_engine_gate", exception.Message));
            }

            var engine = _engine;
            if (engine is not null)
            {
                if (reason == MonoTorrentSuspensionReason.ServiceShutdown && !transitionToken.IsCancellationRequested)
                {
                    try
                    {
                        await engine.StopAllAsync(TimeSpan.FromSeconds(2)).WaitAsync(transitionToken);
                    }
                    catch (Exception exception)
                    {
                        failures.Add(new MonoTorrentSuspensionFailure("graceful_stop", exception.Message));
                    }
                }

                try
                {
                    engine.Dispose();
                    engineReleased = true;
                }
                catch (Exception exception)
                {
                    failures.Add(new MonoTorrentSuspensionFailure("dispose_engine", exception.Message));
                }
            }
        }
        finally
        {
            if (engineReleased)
            {
                ClearRuntimeEngineState();
                _engineReleaseFailed = false;
            }
            else
            {
                _engineReleaseFailed = true;
                _recovered = false;
                _lastRecoveryResult = null;
            }
            if (engineGateHeld)
            {
                _gate.Release();
            }
            if (synchronizationGateHeld)
            {
                _synchronizationGate.Release();
            }
        }

        var result = new MonoTorrentSuspensionResult(
            engineWasActive,
            engineReleased,
            failures,
            DateTimeOffset.UtcNow
        );
        await WriteLifecycleTransitionAsync(reason, result);
        return result;
    }

    private void ClearRuntimeEngineState()
    {
        foreach (var torrentId in _managers.Keys)
        {
            finalizationProbeCoordinator.Remove(torrentId);
            managerStopCoordinator.Remove(torrentId);
            metadataResetCoordinator.Remove(torrentId);
        }

        finalizationProbeCoordinator.Clear();
        managerStopCoordinator.Clear();
        metadataResetCoordinator.Reset();
        _managers.Clear();
        lock (_observedTorrentIdsLock)
        {
            _observedTorrentIds.Clear();
        }

        _torrentStepFailureSignatures.Clear();
        _liveTransferValuesPersistedAt.Clear();
        _observedUploadedSessionBytes.Clear();
        _torrentIdsByManager.Clear();
        _downloadRecoveryStates.Clear();
        _downloadRecoveryAttemptCounts.Clear();
        _metadataRecoveryStates.Clear();
        _metadataRecoveryAttemptCounts.Clear();
        _connectionActivitySummaries.Clear();
        _peerDiscoveryAnnounceTasks.Clear();
        _engine = null;
        _engineReleaseFailed = false;
        _initialized = false;
        _recovered = false;
        _lastRecoveryResult = null;
    }

    private void RenewBackgroundOperationCancellation()
    {
        if (!_backgroundOperationCts.IsCancellationRequested)
        {
            return;
        }

        _backgroundOperationCts.Dispose();
        _backgroundOperationCts = new CancellationTokenSource();
    }

    private async Task WriteLifecycleTransitionAsync(
        MonoTorrentSuspensionReason reason,
        MonoTorrentSuspensionResult result)
    {
        if (!result.EngineWasActive && result.Failures.Count == 0)
        {
            return;
        }

        if (result.Succeeded)
        {
            _lastLifecycleFailureSignature = null;
            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level = ActivityLogLevel.Information,
                    Category = "engine",
                    EventType = "engine.monotorrent.suspended",
                    Message = "MonoTorrent engine activity was suspended.",
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(new { Reason = reason.ToString(), result.CompletedAtUtc }),
                },
                CancellationToken.None
            );
            return;
        }

        var failureSignature = string.Join(
            "|",
            new[] { reason.ToString() }.Concat(
                result.Failures.Select(failure => $"{failure.Phase}:{failure.TorrentId}:{failure.Message}")
            )
        );
        if (string.Equals(_lastLifecycleFailureSignature, failureSignature, StringComparison.Ordinal))
        {
            return;
        }

        _lastLifecycleFailureSignature = failureSignature;
        await activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level = ActivityLogLevel.Error,
                Category = VpnEgressActivityEvents.Category,
                EventType = VpnEgressActivityEvents.EngineTransitionFailed,
                Message = "MonoTorrent engine transition did not complete cleanly.",
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(
                    new
                    {
                        Reason = reason.ToString(),
                        result.EngineWasActive,
                        result.EngineReleased,
                        result.CompletedAtUtc,
                        result.Failures,
                    }
                ),
            },
            CancellationToken.None
        );
    }

    private async Task EnsureInitializedAsync(CancellationToken cancellationToken)
    {
        if (_serviceOptions.EngineMode != TorrentEngineMode.MonoTorrent)
        {
            throw new InvalidOperationException(
                "MonoTorrent engine adapter cannot initialize when EngineMode is not MonoTorrent."
            );
        }

        if (_initialized)
        {
            return;
        }

        await _gate.WaitAsync(cancellationToken);

        try
        {
            if (_initialized)
            {
                return;
            }

            var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
            var cacheDirectory  = Path.Combine(servicePaths.StorageRootPath, "monotorrent-cache");
            Directory.CreateDirectory(cacheDirectory);

            var engineSettingsBuilder = new EngineSettingsBuilder
            {
                AllowedEncryption            = MonoTorrentConnectionPolicy.CreateAllowedEncryption(runtimeSettings.EngineEncryptionMode),
                AllowLocalPeerDiscovery        = _serviceOptions.EngineAllowLocalPeerDiscovery,
                AllowPortForwarding            = _serviceOptions.EngineAllowPortForwarding,
                CacheDirectory                 = cacheDirectory,
                AutoSaveLoadFastResume         = true,
                AutoSaveLoadMagnetLinkMetadata = true,
                UsePartialFiles                = false,
                MaximumConnections             = runtimeSettings.EngineMaximumConnections,
                MaximumHalfOpenConnections     = runtimeSettings.EngineMaximumHalfOpenConnections,
                MaximumDownloadRate            = runtimeSettings.EngineMaximumDownloadRateBytesPerSecond,
                MaximumUploadRate              = runtimeSettings.EngineMaximumUploadRateBytesPerSecond,
                DhtEndPoint                    = new IPEndPoint(IPAddress.Any, _serviceOptions.EngineDhtPort),
                ListenEndPoints                = MonoTorrentConnectionPolicy.CreateListenEndPoints(_serviceOptions.EngineListenPort),
            };

            _engine = new ClientEngine(engineSettingsBuilder.ToSettings());
            appliedEngineSettingsState.Set(
                runtimeSettings.EngineAllowPeerExchange,
                runtimeSettings.EngineEncryptionMode, runtimeSettings.EngineMaximumConnections,
                runtimeSettings.EngineMaximumHalfOpenConnections,
                runtimeSettings.EngineMaximumDownloadRateBytesPerSecond,
                runtimeSettings.EngineMaximumUploadRateBytesPerSecond
            );
            _initialized = true;

            await WriteCacheAuditAsync(cacheDirectory, cancellationToken);

            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level             = ActivityLogLevel.Information,
                    Category          = "engine",
                    EventType         = "engine.monotorrent.ready",
                    Message           = "MonoTorrent engine is initialized and ready.",
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(
                        new
                        {
                            cacheDirectory,
                            _serviceOptions.EngineListenPort,
                            _serviceOptions.EngineDhtPort,
                            _serviceOptions.EngineAllowPortForwarding,
                            _serviceOptions.EngineAllowLocalPeerDiscovery,
                            runtimeSettings.EngineAllowPeerExchange,
                            runtimeSettings.EngineEncryptionMode,
                            AllowedEncryption = engineSettingsBuilder.AllowedEncryption.Select(item => item.ToString()).ToArray(),
                            ListenEndPoints = engineSettingsBuilder.ListenEndPoints.ToDictionary(
                                item => item.Key, item => item.Value.ToString()
                            ),
                            runtimeSettings.EngineMaximumConnections,
                            runtimeSettings.EngineMaximumHalfOpenConnections,
                            runtimeSettings.EngineMaximumDownloadRateBytesPerSecond,
                            runtimeSettings.EngineMaximumUploadRateBytesPerSecond,
                            runtimeSettings.EngineConnectionFailureLogBurstLimit,
                            runtimeSettings.EngineConnectionFailureLogWindowSeconds,
                            UsePartialFiles = false,
                            PartialFileSuffix = string.Empty,
                            runtimeSettings.SeedingStopMode, runtimeSettings.SeedingStopRatio,
                            runtimeSettings.SeedingStopMinutes,
                        }
                    ),
                }, cancellationToken
            );
        }
        finally
        {
            _gate.Release();
        }
    }

    private async Task<TorrentManager> AddOrGetManagerAsync(TorrentSnapshot snapshot,
        CancellationToken                                                   cancellationToken)
    {
        if (_managers.TryGetValue(snapshot.TorrentId, out var existingManager))
        {
            return existingManager;
        }

        var magnet = MagnetLink.Parse(snapshot.MagnetUri);
        var recoveryDownloadRootPath =
                MonoTorrentRecoveryPathResolver.ResolveDownloadRootPath(snapshot, servicePaths.DownloadRootPath);
        var manager = await MeasureMonoTorrentOperationAsync(
            "engine_add_recovered_magnet",
            snapshot.TorrentId,
            snapshot.Name,
            async () => await _engine!.AddAsync(
                magnet,
                recoveryDownloadRootPath,
                CreateTorrentSettings(appliedEngineSettingsState.EngineAllowPeerExchange)
            )
        );
        RegisterManager(snapshot.TorrentId, manager);
        _managers[snapshot.TorrentId] = manager;
        return manager;
    }

    private async Task<(TorrentSnapshot Snapshot, TorrentManager Manager)> GetRequiredManagedTorrentAsync(
        Guid torrentId, CancellationToken cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        if (!_recovered)
        {
            await RecoverAsync(cancellationToken);
        }

        TorrentManager? manager;

        await _gate.WaitAsync(cancellationToken);
        try
        {
            _managers.TryGetValue(torrentId, out manager);
        }
        finally
        {
            _gate.Release();
        }

        var snapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken);
        ThrowIfAutomaticMetadataResetRunning(torrentId);
        if (snapshot is null || manager is null)
        {
            throw new ServiceOperationException(
                "torrent_not_found", $"Torrent '{torrentId}' was not found.", StatusCodes.Status404NotFound,
                nameof(torrentId)
            );
        }

        return (snapshot, manager);
    }

    private async Task<(TorrentSnapshot Snapshot, TorrentManager? Manager)> GetTorrentWithOptionalManagerAsync(
        Guid torrentId, CancellationToken cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        if (!_recovered)
        {
            await RecoverAsync(cancellationToken);
        }

        TorrentManager? manager;
        await _gate.WaitAsync(cancellationToken);
        try
        {
            _managers.TryGetValue(torrentId, out manager);
        }
        finally
        {
            _gate.Release();
        }

        var snapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken);
        ThrowIfAutomaticMetadataResetRunning(torrentId);
        return snapshot is null
            ? throw new ServiceOperationException(
                "torrent_not_found", $"Torrent '{torrentId}' was not found.", StatusCodes.Status404NotFound,
                nameof(torrentId))
            : (snapshot, manager);
    }

    private IDisposable AcquireExecutionLease()
    {
        return executionGate.TryAcquire() ?? throw new ServiceOperationException(
            "vpn_egress_not_validated",
            "Torrent processing is unavailable until VPN egress is validated.",
            StatusCodes.Status503ServiceUnavailable
        );
    }

    private void ThrowIfAutomaticMetadataResetRunning(Guid torrentId)
    {
        if (!metadataResetCoordinator.IsRunning(torrentId))
        {
            return;
        }

        throw new ServiceOperationException(
            "metadata_reset_in_progress",
            $"Torrent '{torrentId}' is currently recreating its metadata discovery session.",
            StatusCodes.Status409Conflict,
            nameof(torrentId));
    }

    private async Task ReconcileRuntimeQueueAsync(CancellationToken cancellationToken)
    {
        var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
        var now             = DateTimeOffset.UtcNow;

        var managedTorrents = await GetManagedTorrentsAsync(cancellationToken);
        await ReconcileSeedingQueueAsync(managedTorrents, runtimeSettings, now, cancellationToken);

        managedTorrents = await GetManagedTorrentsAsync(cancellationToken);
        await ReconcileOperatorQueueAsync(managedTorrents, runtimeSettings, now, cancellationToken);
    }

    private async Task ReconcileOperatorQueueAsync(
        IReadOnlyList<(TorrentSnapshot Snapshot, TorrentManager Manager)> managedTorrents,
        RuntimeSettingsSnapshot runtimeSettings, DateTimeOffset now, CancellationToken cancellationToken)
    {
        var waitingMetadataCount = managedTorrents.Count(entry =>
            entry.Snapshot.DesiredState == TorrentDesiredState.Runnable && !entry.Snapshot.IsQueueHeld &&
            !entry.Manager.HasMetadata && !entry.Manager.Complete && !IsManagerRunning(entry.Manager));
        var expiredMetadata = managedTorrents
            .Where(entry => !entry.Manager.HasMetadata && !entry.Manager.Complete && IsManagerRunning(entry.Manager))
            .Where(entry => entry.Snapshot.MetadataResolutionAttemptStartedAtUtc is { } startedAt &&
                            now - startedAt >= TimeSpan.FromMinutes(
                                runtimeSettings.MetadataResolutionTimeSliceMinutes))
            .OrderBy(entry => entry.Snapshot.MetadataResolutionAttemptStartedAtUtc)
            .ThenBy(entry => entry.Snapshot.OrdinaryQueueOrder)
            .Take(waitingMetadataCount)
            .ToArray();

        foreach (var (snapshot, manager) in expiredMetadata)
        {
            await RunTorrentStepAsync(snapshot.TorrentId, snapshot.Name, "metadata_time_slice", async () =>
            {
                var startedAt = snapshot.MetadataResolutionAttemptStartedAtUtc;
                var isProtectedPriorityAttempt = snapshot.PriorityQueueOrder is not null;
                var remainingPriorityAttempts = isProtectedPriorityAttempt
                    ? Math.Max(0, (snapshot.PriorityMetadataAttemptsRemaining ?? 1) - 1)
                    : 0;
                await EnsureManagerStoppedAsync(manager, cancellationToken);
                var queued = CreateQueuedSnapshot(CreateUpdatedSnapshot(snapshot, manager, now), now);
                queued.MetadataResolutionAttemptStartedAtUtc = null;
                queued.MetadataResolutionLastYieldedAtUtc = now;
                await SaveSnapshotAsync(queued, cancellationToken, observeHistory: false);
                if (isProtectedPriorityAttempt)
                {
                    await torrentStateStore.YieldPriorityMetadataAttemptAsync(
                        snapshot.TorrentId, remainingPriorityAttempts, cancellationToken);
                    await WriteQueueRuntimeEventAsync(
                        remainingPriorityAttempts > 0
                            ? "torrent.queue.priority_metadata_attempt_yielded"
                            : "torrent.queue.priority_metadata_attempts_expired",
                        remainingPriorityAttempts > 0
                            ? $"Priority metadata resolution for torrent '{snapshot.Name}' exhausted an attempt and moved to the priority queue tail."
                            : $"Priority metadata resolution for torrent '{snapshot.Name}' exhausted its final attempt and moved to the ordinary queue tail.",
                        snapshot,
                        new
                        {
                            AttemptStartedAtUtc = startedAt,
                            YieldedAtUtc = now,
                            TimeSliceMinutes = runtimeSettings.MetadataResolutionTimeSliceMinutes,
                            RemainingPriorityAttempts = remainingPriorityAttempts,
                        }, cancellationToken);
                }
                else
                {
                    await torrentStateStore.AssignNextOrdinaryQueueOrderAsync(snapshot.TorrentId, cancellationToken);
                    await WriteQueueRuntimeEventAsync(
                        "torrent.metadata.resolution_yielded",
                        $"Metadata resolution for torrent '{snapshot.Name}' yielded its slot to queued work.", snapshot,
                        new { AttemptStartedAtUtc = startedAt, YieldedAtUtc = now,
                            TimeSliceMinutes = runtimeSettings.MetadataResolutionTimeSliceMinutes }, cancellationToken);
                }

                InvalidateTickSnapshot(snapshot.TorrentId);
                var persistedQueued = await ReadTickSnapshotAsync(snapshot.TorrentId, cancellationToken) ?? queued;
                await torrentHistoryService.ObserveSnapshotAsync(persistedQueued, cancellationToken);
            }, cancellationToken);
        }

        managedTorrents = await GetManagedTorrentsAsync(cancellationToken);
        var policy = EvaluateManagedQueuePolicy(managedTorrents, runtimeSettings);
        if (policy.HeldReleaseOrder.Count > 0)
        {
            await torrentStateStore.ReleaseQueueHoldsAsync(policy.HeldReleaseOrder, cancellationToken);
            foreach (var releasedTorrentId in policy.HeldReleaseOrder)
            {
                InvalidateTickSnapshot(releasedTorrentId);
            }
            foreach (var torrentId in policy.HeldReleaseOrder)
            {
                var snapshot = managedTorrents.First(entry => entry.Snapshot.TorrentId == torrentId).Snapshot;
                await WriteQueueRuntimeEventAsync(
                    "torrent.queue.hold_auto_released",
                    $"Released queue hold for torrent '{snapshot.Name}' after ordinary queued work was exhausted.",
                    snapshot, new { snapshot.OrdinaryQueueOrder }, cancellationToken);
            }
            managedTorrents = await GetManagedTorrentsAsync(cancellationToken);
            policy = EvaluateManagedQueuePolicy(managedTorrents, runtimeSettings);
        }

        foreach (var torrentId in policy.StopActiveTorrentIds)
        {
            var torrentName = managedTorrents.FirstOrDefault(entry => entry.Snapshot.TorrentId == torrentId)
                .Snapshot?.Name;
            await RunTorrentStepAsync(torrentId, torrentName, "queue_stop", async () =>
            {
                var (snapshot, manager) = managedTorrents.First(entry => entry.Snapshot.TorrentId == torrentId);
                await EnsureManagerStoppedAsync(manager, cancellationToken);
                var queued = CreateQueuedSnapshot(CreateUpdatedSnapshot(snapshot, manager, now), now);
                queued.MetadataResolutionAttemptStartedAtUtc = null;
                var priorityDisplacement = policy.PriorityMetadataDisplacementTorrentId == torrentId;
                if (priorityDisplacement)
                {
                    queued.MetadataResolutionLastYieldedAtUtc = now;
                }
                await SaveSnapshotAsync(queued, cancellationToken);
                if (priorityDisplacement)
                {
                    await torrentStateStore.AssignNextOrdinaryQueueOrderAsync(torrentId, cancellationToken);
                    InvalidateTickSnapshot(torrentId);
                    await WriteQueueRuntimeEventAsync(
                        "torrent.queue.priority_displaced_metadata",
                        $"Returned metadata resolution for torrent '{snapshot.Name}' to the queue for priority work.",
                        snapshot, new { DisplacedTorrentId = torrentId }, cancellationToken);
                }
            }, cancellationToken);
        }

        managedTorrents = await GetManagedTorrentsAsync(cancellationToken);
        await AdmitQueuedTorrentsAsync(
            managedTorrents, policy.AdmissionOrder, now, cancellationToken);

        managedTorrents = await GetManagedTorrentsAsync(cancellationToken);
        var rotationSelection = EvaluateDownloadRotation(
            managedTorrents, runtimeSettings, now);
        var successfulYieldCount = 0;
        foreach (var torrentId in rotationSelection.YieldTorrentIds)
        {
            var entry = managedTorrents.First(candidate => candidate.Snapshot.TorrentId == torrentId);
            var replacementTorrentId = rotationSelection.ReplacementTorrentIds
                .Skip(successfulYieldCount)
                .FirstOrDefault();
            var outcome = DownloadRotationYieldOutcome.NoLongerEligible;
            var rotationStepCompleted = await RunTorrentStepAsync(
                torrentId,
                entry.Snapshot.Name,
                "download_rotation",
                async () => outcome = await TryYieldStaleDownloadAsync(
                    entry.Snapshot,
                    entry.Manager,
                    replacementTorrentId == Guid.Empty ? null : replacementTorrentId,
                    runtimeSettings,
                    now,
                    cancellationToken),
                cancellationToken);
            if (!rotationStepCompleted)
            {
                // A failed yield may have left its slot ambiguous; admit no replacement on this tick.
                return;
            }

            if (outcome == DownloadRotationYieldOutcome.StopFailed)
            {
                break;
            }

            if (outcome == DownloadRotationYieldOutcome.Yielded)
            {
                successfulYieldCount++;
            }
        }

        if (successfulYieldCount == 0)
        {
            return;
        }

        managedTorrents = await GetManagedTorrentsAsync(cancellationToken);
        policy = EvaluateManagedQueuePolicy(managedTorrents, runtimeSettings);
        await AdmitQueuedTorrentsAsync(
            managedTorrents, policy.AdmissionOrder, now, cancellationToken);
    }

    private async Task AdmitQueuedTorrentsAsync(
        IReadOnlyList<(TorrentSnapshot Snapshot, TorrentManager Manager)> managedTorrents,
        IReadOnlyList<Guid> admissionOrder,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        foreach (var torrentId in admissionOrder)
        {
            var torrentName = managedTorrents.FirstOrDefault(entry => entry.Snapshot.TorrentId == torrentId)
                .Snapshot?.Name;
            await RunTorrentStepAsync(torrentId, torrentName, "admission", async () =>
            {
                var (snapshot, manager) = managedTorrents.First(entry => entry.Snapshot.TorrentId == torrentId);
                var current = await ReadTickSnapshotAsync(torrentId, cancellationToken);
                if (current is null || current.State != ContractTorrentState.Queued ||
                    current.DesiredState != TorrentDesiredState.Runnable || current.IsQueueHeld || manager.Complete)
                {
                    return;
                }

                await EnsureManagerStartedAsync(manager, cancellationToken);
                var updated = CreateUpdatedSnapshot(current, manager, now);
                updated.State = manager.HasMetadata
                    ? ContractTorrentState.Downloading
                    : ContractTorrentState.ResolvingMetadata;
                updated.MetadataResolutionAttemptStartedAtUtc = manager.HasMetadata ? null : now;
                updated.ErrorMessage = null;
                await SaveSnapshotAsync(updated, cancellationToken);
                if (current.PriorityQueueOrder is not null && manager.HasMetadata)
                {
                    await torrentStateStore.ClearPriorityQueueOrderAsync(torrentId, cancellationToken);
                    InvalidateTickSnapshot(torrentId);
                }
            }, cancellationToken);
        }
    }

    private async Task<DownloadRotationYieldOutcome> TryYieldStaleDownloadAsync(
        TorrentSnapshot selectedSnapshot,
        TorrentManager manager,
        Guid? replacementTorrentId,
        RuntimeSettingsSnapshot runtimeSettings,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        var current = await ReadTickSnapshotAsync(selectedSnapshot.TorrentId, cancellationToken);
        if (current is null)
        {
            return DownloadRotationYieldOutcome.NoLongerEligible;
        }

        var projected = CreateUpdatedSnapshot(current, manager, now);
        if (!IsDownloadStillEligibleToYield(projected, manager, runtimeSettings, now))
        {
            await SaveSnapshotAsync(projected, cancellationToken);
            return DownloadRotationYieldOutcome.NoLongerEligible;
        }

        try
        {
            await EnsureManagerStoppedAsync(manager, cancellationToken, current.TorrentId);
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception exception)
        {
            await WriteDownloadRotationFailureAsync(
                "torrent.download.rotation_stop_failed",
                $"Could not stop stale download '{current.Name}'; rotation will retry it on a later tick.",
                current,
                exception,
                new
                {
                    current.DownloadNoProgressStartedAtUtc,
                    IntervalMinutes = runtimeSettings.DownloadNoProgressTimeSliceMinutes,
                    ReplacementTorrentId = replacementTorrentId,
                });
            return DownloadRotationYieldOutcome.StopFailed;
        }

        var stoppedProjection = CreateUpdatedSnapshot(projected, manager, now);
        if (stoppedProjection.DownloadedBytes > projected.DownloadedBytes)
        {
            await RestoreDownloadAfterLateProgressAsync(
                stoppedProjection, manager, runtimeSettings, now, cancellationToken);
            return DownloadRotationYieldOutcome.NoLongerEligible;
        }

        var yielded = CreateQueuedSnapshot(stoppedProjection, now);
        yielded.DownloadNoProgressStartedAtUtc = null;
        yielded.DownloadLastYieldedAtUtc = now;
        yielded.IsDownloadYielded = true;
        yielded.PriorityQueueOrder = null;
        yielded.PriorityMetadataAttemptsRemaining = null;

        try
        {
            await SaveSnapshotAsync(yielded, cancellationToken, observeHistory: false);
        }
        catch (Exception persistenceException)
        {
            InvalidateTickSnapshot(yielded.TorrentId);
            TorrentSnapshot? persistedAfterFailure = null;
            Exception? verificationException = null;
            try
            {
                persistedAfterFailure = await torrentStateStore.GetAsync(
                    yielded.TorrentId, CancellationToken.None);
            }
            catch (Exception exception)
            {
                verificationException = exception;
            }

            var yieldWasCommitted = persistedAfterFailure is
            {
                State: ContractTorrentState.Queued,
                DesiredState: TorrentDesiredState.Runnable,
                IsDownloadYielded: true,
            } && persistedAfterFailure.DownloadLastYieldedAtUtc == now;
            Exception? restartException = null;
            var restartAttempted = persistedAfterFailure is not null && !yieldWasCommitted;
            if (restartAttempted)
            {
                try
                {
                    await EnsureManagerStartedAsync(manager, CancellationToken.None);
                }
                catch (Exception exception)
                {
                    restartException = exception;
                }
            }

            await WriteDownloadRotationFailureAsync(
                "torrent.download.rotation_persist_failed",
                $"Stopped stale download '{current.Name}' but could not persist its yielded state; no replacement was admitted.",
                current,
                persistenceException,
                new
                {
                    YieldWasCommitted = yieldWasCommitted,
                    PersistenceVerificationError = verificationException?.Message,
                    RestartAttempted = restartAttempted,
                    RestartSucceeded = restartAttempted && restartException is null,
                    RestartError = restartException?.Message,
                    ReplacementTorrentId = replacementTorrentId,
                });
            throw;
        }

        await torrentHistoryService.ObserveSnapshotAsync(yielded, cancellationToken);
        await WriteQueueRuntimeEventAsync(
            "torrent.download.rotation_yielded",
            $"Download '{yielded.Name}' yielded its slot after receiving no durable payload progress.",
            yielded,
            new
            {
                yielded.DownloadedBytes,
                NoProgressStartedAtUtc = projected.DownloadNoProgressStartedAtUtc,
                YieldedAtUtc = now,
                NoProgressMinutes = projected.DownloadNoProgressStartedAtUtc is { } startedAt
                    ? (now - startedAt).TotalMinutes
                    : (double?) null,
                IntervalMinutes = runtimeSettings.DownloadNoProgressTimeSliceMinutes,
                PriorState = current.State,
                ReplacementTorrentId = replacementTorrentId,
                QueueDisposition = "automatically_yielded",
            },
            cancellationToken);
        return DownloadRotationYieldOutcome.Yielded;
    }

    private async Task RestoreDownloadAfterLateProgressAsync(
        TorrentSnapshot stoppedProjection,
        TorrentManager manager,
        RuntimeSettingsSnapshot runtimeSettings,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        await EnsureManagerStartedAsync(manager, cancellationToken);
        var restored = CreateUpdatedSnapshot(stoppedProjection, manager, now);
        restored.State = ContractTorrentState.Downloading;
        restored.DownloadNoProgressStartedAtUtc = now;
        restored.IsDownloadYielded = false;
        restored.ErrorMessage = null;
        await SaveSnapshotAsync(restored, cancellationToken);
        await WriteQueueRuntimeEventAsync(
            "torrent.download.rotation_late_progress",
            $"Download '{restored.Name}' remained active because durable payload progress arrived during rotation.",
            restored,
            new
            {
                restored.DownloadedBytes,
                IntervalMinutes = runtimeSettings.DownloadNoProgressTimeSliceMinutes,
            },
            cancellationToken);
    }

    private Task WriteDownloadRotationFailureAsync(
        string eventType,
        string message,
        TorrentSnapshot snapshot,
        Exception exception,
        object details)
        => activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level = ActivityLogLevel.Warning,
                Category = "torrent",
                EventType = eventType,
                Message = message,
                TorrentId = snapshot.TorrentId,
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(new
                {
                    Error = exception.Message,
                    ExceptionType = exception.GetType().FullName,
                    Details = details,
                }),
            },
            CancellationToken.None);

    private static bool IsDownloadStillEligibleToYield(
        TorrentSnapshot snapshot,
        TorrentManager manager,
        RuntimeSettingsSnapshot runtimeSettings,
        DateTimeOffset now)
        => snapshot.DesiredState == TorrentDesiredState.Runnable && !snapshot.IsQueueHeld &&
           manager.HasMetadata && !manager.Complete && IsManagerRunning(manager) &&
           snapshot.ProgressPercent < 100 && snapshot.DownloadNoProgressStartedAtUtc is { } startedAt &&
           now - startedAt >= TimeSpan.FromMinutes(runtimeSettings.DownloadNoProgressTimeSliceMinutes);

    private static TorrentQueuePolicyResult EvaluateManagedQueuePolicy(
        IReadOnlyList<(TorrentSnapshot Snapshot, TorrentManager Manager)> managedTorrents,
        RuntimeSettingsSnapshot runtimeSettings)
        => TorrentQueuePolicy.Evaluate(
            CreateManagedQueuePolicyItems(managedTorrents),
            runtimeSettings.MaxActiveMetadataResolutions,
            runtimeSettings.MaxActiveDownloads);

    private static TorrentDownloadRotationSelection EvaluateDownloadRotation(
        IReadOnlyList<(TorrentSnapshot Snapshot, TorrentManager Manager)> managedTorrents,
        RuntimeSettingsSnapshot runtimeSettings,
        DateTimeOffset now)
        => TorrentDownloadRotationPolicy.Evaluate(
            CreateManagedQueuePolicyItems(managedTorrents),
            runtimeSettings.MaxActiveMetadataResolutions,
            runtimeSettings.MaxActiveDownloads,
            TimeSpan.FromMinutes(runtimeSettings.DownloadNoProgressTimeSliceMinutes),
            now);

    private static TorrentQueuePolicyItem[] CreateManagedQueuePolicyItems(
        IReadOnlyList<(TorrentSnapshot Snapshot, TorrentManager Manager)> managedTorrents)
        => managedTorrents.Select(entry => new TorrentQueuePolicyItem(
            entry.Snapshot,
            entry.Manager.HasMetadata ? TorrentQueueWorkKind.Download : TorrentQueueWorkKind.Metadata,
            IsManagerRunning(entry.Manager),
            entry.Manager.Complete)).ToArray();

    private Task WriteQueueRuntimeEventAsync(string eventType, string message, TorrentSnapshot snapshot,
        object details, CancellationToken cancellationToken)
        => activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level = ActivityLogLevel.Information,
                Category = "engine",
                EventType = eventType,
                Message = message,
                TorrentId = snapshot.TorrentId,
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(details),
            }, cancellationToken);

    private async Task FlushManagedSnapshotsForShutdownAsync(
        CancellationToken cancellationToken,
        ICollection<MonoTorrentSuspensionFailure> failures)
    {
        var now             = DateTimeOffset.UtcNow;
        var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);

        foreach (var (torrentId, manager) in _managers)
        {
            try
            {
                var snapshot = await torrentStateStore.GetAsync(torrentId, cancellationToken);
                if (snapshot is null)
                {
                    continue;
                }

                var updatedSnapshot = CreateUpdatedSnapshot(snapshot, manager, now);
                if (ShouldPreservePersistedCompletion(snapshot, manager))
                {
                    updatedSnapshot = CreateRecoveredCompletedSnapshot(snapshot, updatedSnapshot, now);
                } else
                {
                    updatedSnapshot = NormalizeCompletedErrorIfPayloadVisible(
                        updatedSnapshot,
                        finalizationResult: null,
                        now
                    );
                }

                if (manager.Complete && updatedSnapshot.ProgressPercent >= 100d &&
                    updatedSnapshot.State == ContractTorrentState.Queued)
                {
                    updatedSnapshot = CreateRecoveredCompletedSnapshot(updatedSnapshot, updatedSnapshot, now);
                }

                updatedSnapshot.State = snapshot.State;
                updatedSnapshot.DesiredState = snapshot.DesiredState;
                updatedSnapshot.ConnectedPeerCount = 0;
                updatedSnapshot.DownloadRateBytesPerSecond = 0;
                updatedSnapshot.UploadRateBytesPerSecond = 0;

                await SaveSnapshotAsync(
                    updatedSnapshot, cancellationToken, force: true, observeHistory: false, baseline: snapshot);
            }
            catch (Exception exception)
            {
                failures.Add(new MonoTorrentSuspensionFailure("flush_snapshot", exception.Message, torrentId));
            }
        }
    }

    private async Task<List<(TorrentSnapshot Snapshot, TorrentManager Manager)>> GetManagedTorrentsAsync(
        CancellationToken cancellationToken)
    {
        List<KeyValuePair<Guid, TorrentManager>> managers;

        await _gate.WaitAsync(cancellationToken);
        try
        {
            managers = _managers.ToList();
        }
        finally
        {
            _gate.Release();
        }

        var managedTorrents = new List<(TorrentSnapshot Snapshot, TorrentManager Manager)>(managers.Count);
        foreach (var entry in managers)
        {
            await RunTorrentStepAsync(entry.Key, entry.Value.Name, "read", async () =>
            {
                var snapshot = await ReadTickSnapshotAsync(entry.Key, cancellationToken);
                if (snapshot is not null && payloadRejections?.IsBlocked(entry.Key) != true)
                {
                    managedTorrents.Add((snapshot, entry.Value));
                }
            }, cancellationToken);
        }

        return managedTorrents;
    }

    /// <summary>
    /// Holds the torrent rows read once at the start of a tick. Steps read from it instead of the database, and every
    /// write or database-side queue change refreshes or drops that torrent's entry.
    /// </summary>
    private sealed class TickSnapshotCache(Dictionary<Guid, TorrentSnapshot?> snapshots)
    {
        public Dictionary<Guid, TorrentSnapshot?> Snapshots { get; } = snapshots;
        public bool Active { get; set; } = true;
    }

    private TickSnapshotCache? ActiveTickSnapshotCache
        => _tickSnapshotCache.Value is { Active: true } cache ? cache : null;

    private async Task<TorrentSnapshot?> ReadTickSnapshotAsync(Guid torrentId, CancellationToken cancellationToken)
    {
        var cache = ActiveTickSnapshotCache;
        if (cache is null)
        {
            return await torrentStateStore.GetAsync(torrentId, cancellationToken);
        }

        if (!cache.Snapshots.TryGetValue(torrentId, out var cached))
        {
            cached = await torrentStateStore.GetAsync(torrentId, cancellationToken);
            cache.Snapshots[torrentId] = cached;
        }

        // Callers mutate snapshots freely, so they always get their own copy.
        return cached?.Clone();
    }

    private void InvalidateTickSnapshot(Guid torrentId)
        => ActiveTickSnapshotCache?.Snapshots.Remove(torrentId);

    /// <summary>
    /// Persists a torrent snapshot only when something durable changed. Last activity advances only for real activity
    /// (state, downloaded or uploaded bytes, metadata, callback status) or an operator action; rates and peer counts
    /// alone are saved at most once per <see cref="LiveTransferValuesPersistInterval"/>.
    /// </summary>
    /// <returns><see langword="true"/> when the snapshot was written.</returns>
    private async Task<bool> SaveSnapshotAsync(TorrentSnapshot updated, CancellationToken cancellationToken,
        bool operatorAction = false, bool force = false, bool observeHistory = true, TorrentSnapshot? baseline = null)
    {
        baseline ??= await ReadTickSnapshotAsync(updated.TorrentId, cancellationToken);
        if (baseline is null)
        {
            // The record was removed; writing or observing history would resurrect nothing useful.
            return false;
        }

        var now = DateTimeOffset.UtcNow;
        TorrentQueueIntentTransitions.Normalize(updated);
        updated.LastActivityAtUtc = operatorAction || IsRealActivity(baseline, updated)
            ? now
            : baseline.LastActivityAtUtc;

        if (!force && !operatorAction && !DurableValuesDiffer(baseline, updated))
        {
            var liveValuesChanged = baseline.DownloadRateBytesPerSecond != updated.DownloadRateBytesPerSecond ||
                                    baseline.UploadRateBytesPerSecond != updated.UploadRateBytesPerSecond ||
                                    baseline.ConnectedPeerCount != updated.ConnectedPeerCount;
            if (!liveValuesChanged ||
                (_liveTransferValuesPersistedAt.TryGetValue(updated.TorrentId, out var lastPersistedAt) &&
                 now - lastPersistedAt < LiveTransferValuesPersistInterval))
            {
                return false;
            }
        }

        if (!operatorAction)
        {
            // Automatic writes must not regress callback progress recorded outside the synchronization gate; operator
            // actions (such as a callback retry) set the callback state deliberately.
            await PreserveLatestPersistedCallbackProgressAsync(updated, cancellationToken);
        }

        await torrentStateStore.UpdateAsync(updated, cancellationToken);
        _liveTransferValuesPersistedAt[updated.TorrentId] = now;
        if (ActiveTickSnapshotCache is { } cache)
        {
            // Re-read so the cache matches database-side adjustments made by the update statement.
            cache.Snapshots[updated.TorrentId] = await torrentStateStore.GetAsync(updated.TorrentId, cancellationToken);
        }

        if (observeHistory)
        {
            await torrentHistoryService.ObserveSnapshotAsync(updated, cancellationToken);
        }

        return true;
    }

    private static bool IsRealActivity(TorrentSnapshot baseline, TorrentSnapshot updated)
        => updated.State != baseline.State ||
           updated.DownloadedBytes > baseline.DownloadedBytes ||
           updated.UploadedBytes > baseline.UploadedBytes ||
           (baseline.TotalBytes is null && updated.TotalBytes is not null) ||
           updated.CompletionCallbackState != baseline.CompletionCallbackState;

    private static bool DurableValuesDiffer(TorrentSnapshot baseline, TorrentSnapshot updated)
        => DurableSnapshotProperties.Any(property => !Equals(property.GetValue(baseline), property.GetValue(updated)));

    /// <summary>
    /// Runs one torrent's part of a tick so a failure skips only that torrent. Each distinct failure is logged once per
    /// torrent and phase until that phase succeeds again; cancellation still stops the whole tick.
    /// </summary>
    private async Task<bool> RunTorrentStepAsync(Guid torrentId, string? torrentName, string phase, Func<Task> step,
        CancellationToken cancellationToken)
    {
        try
        {
            await step();
            _torrentStepFailureSignatures.TryRemove((torrentId, phase), out _);
            return true;
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception exception)
        {
            var signature = $"{exception.GetType().FullName}:{exception.Message}";
            if (_torrentStepFailureSignatures.TryGetValue((torrentId, phase), out var previous) &&
                string.Equals(previous, signature, StringComparison.Ordinal))
            {
                return false;
            }

            _torrentStepFailureSignatures[(torrentId, phase)] = signature;
            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level = ActivityLogLevel.Error,
                    Category = "engine",
                    EventType = "torrent.sync.failed",
                    Message = $"Torrent '{torrentName ?? torrentId.ToString()}' was skipped during {phase}: {exception.Message}",
                    TorrentId = torrentId,
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(new
                    {
                        Phase = phase,
                        ExceptionType = exception.GetType().FullName,
                    }),
                },
                CancellationToken.None);
            return false;
        }
    }

    private async Task<List<PendingCallbackWork>>
            SynchronizeCoreAsync(CancellationToken cancellationToken, bool includeAutomaticRecovery = true)
    {
        await EnsureInitializedAsync(cancellationToken);

        List<KeyValuePair<Guid, TorrentManager>> managers;

        await _gate.WaitAsync(cancellationToken);
        try
        {
            if (!_recovered)
            {
                return [];
            }

            managers = _managers.ToList();
        }
        finally
        {
            _gate.Release();
        }

        var tickCache = new TickSnapshotCache(
            (await torrentStateStore.ListAsync(cancellationToken))
            .ToDictionary(snapshot => snapshot.TorrentId, TorrentSnapshot? (snapshot) => snapshot));
        _tickSnapshotCache.Value = tickCache;
        try
        {
            var now                      = DateTimeOffset.UtcNow;
            var runtimeSettings          = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
            var pendingCallbackWork = new List<PendingCallbackWork>();
            var snapshotPersistenceStopwatch = System.Diagnostics.Stopwatch.StartNew();

            foreach (var entry in managers)
            {
                await RunTorrentStepAsync(entry.Key, entry.Value.Name, "synchronize", async () =>
                {
                    var snapshot = await MeasureStorageOperationAsync(
                        "torrent_snapshot_read",
                        entry.Key,
                        async () => await ReadTickSnapshotAsync(entry.Key, cancellationToken)
                    );
                    if (snapshot is null)
                    {
                        return;
                    }

                    if (await RejectInvalidMediaPayloadAsync(snapshot, entry.Value, cancellationToken)) { return; }
                    var observedFiles = GetObservedFilePaths(entry.Value);
                    if (snapshot.State == ContractTorrentState.Completed && IsManagerStoppedForCompletion(entry.Value) &&
                        snapshot.CompletionCallbackState == TorrentCompletionCallbackState.PendingFinalization)
                    {
                        managerStopCoordinator.Remove(snapshot.TorrentId);
                        pendingCallbackWork.Add(
                            new PendingCallbackWork(snapshot, observedFiles, FinalizationResult: null, EngineStopReady: true)
                        );
                        return;
                    }

                    if (CanSkipCompletedSynchronization(snapshot, entry.Value))
                    {
                        finalizationProbeCoordinator.Remove(snapshot.TorrentId);
                        managerStopCoordinator.Remove(snapshot.TorrentId);
                        return;
                    }

                    TorrentSnapshot updatedSnapshot;
                    TorrentCompletionFinalizationCheckResult? finalizationResult = null;
                    var engineStopReady = true;
                    var projectionStopwatch = System.Diagnostics.Stopwatch.StartNew();

                    if (snapshot.DesiredState == TorrentDesiredState.Paused)
                    {
                        if (IsManagerRunning(entry.Value))
                        {
                            await EnsureManagerPausedAsync(entry.Value, cancellationToken);
                        }

                        updatedSnapshot = CreatePausedSnapshot(CreateUpdatedSnapshot(snapshot, entry.Value, now), now);
                    } else
                    {
                        updatedSnapshot = CreateUpdatedSnapshot(snapshot, entry.Value, now);
                        if (entry.Value.HasMetadata && LooksTransferComplete(updatedSnapshot))
                        {
                            finalizationProbeCoordinator.TryTakeCompletedOrSchedule(
                                updatedSnapshot,
                                runtimeSettings,
                                observedFiles,
                                out finalizationResult
                            );
                        }

                        updatedSnapshot = ApplyFileCompletionVisibilityIfNeeded(
                            updatedSnapshot,
                            entry.Value,
                            finalizationResult
                        );
                        updatedSnapshot = NormalizeCompletedErrorIfPayloadVisible(
                            updatedSnapshot,
                            finalizationResult,
                            now
                        );
                        if (updatedSnapshot.State is ContractTorrentState.Seeding or ContractTorrentState.Completed)
                        {
                            var seedingPolicyResult = await ApplySeedingPolicyIfNeededAsync(
                                updatedSnapshot,
                                entry.Value,
                                now,
                                cancellationToken,
                                finalizationResult
                            );
                            updatedSnapshot = seedingPolicyResult.Snapshot;
                            engineStopReady = seedingPolicyResult.EngineStopReady;
                        }
                    }
                    projectionStopwatch.Stop();
                    await durationDiagnostics.RecordIfSlowAsync(
                        "engine",
                        "torrent_snapshot_projection",
                        projectionStopwatch.Elapsed,
                        RuntimeOperationDurationDiagnostics.StorageSlowThreshold,
                        "succeeded",
                        entry.Key,
                        new { TorrentName = snapshot.Name, snapshot.State }
                    );

                    var previousCompletedAtUtc = snapshot.CompletedAtUtc;
                    if (ShouldEvaluateCompletionFinalization(previousCompletedAtUtc, updatedSnapshot) ||
                        ShouldEvaluateTimedOutFinalization(updatedSnapshot))
                    {
                        finalizationResult ??= TorrentCompletionFinalizationProbeCoordinator.CreateDeferredResult(
                            updatedSnapshot,
                            observedFiles,
                            defaultDownloadRootPath: servicePaths.DownloadRootPath
                        );
                    }

                    await completionCallbackProcessor.MarkPendingIfTriggeredAsync(
                        previousCompletedAtUtc,
                        updatedSnapshot,
                        runtimeSettings,
                        now,
                        cancellationToken,
                        finalizationResult
                    );

                    if (ShouldAutoRequeueFinalizationTimeout(updatedSnapshot, finalizationResult))
                    {
                        updatedSnapshot.CompletionCallbackState           = TorrentCompletionCallbackState.PendingFinalization;
                        updatedSnapshot.CompletionCallbackPendingSinceUtc = now;
                        updatedSnapshot.CompletionCallbackInvokedAtUtc    = null;
                        updatedSnapshot.CompletionCallbackLastError       = null;
                    }

                    await MeasureStorageOperationAsync(
                        "torrent_snapshot_write",
                        entry.Key,
                        async () => await SaveSnapshotAsync(updatedSnapshot, cancellationToken)
                    );
                    if (snapshot.PriorityQueueOrder is not null &&
                        snapshot.State == ContractTorrentState.ResolvingMetadata && entry.Value.HasMetadata)
                    {
                        await torrentStateStore.ClearPriorityQueueOrderAsync(entry.Key, cancellationToken);
                        InvalidateTickSnapshot(entry.Key);
                        await WriteQueueRuntimeEventAsync(
                            "torrent.queue.priority_metadata_resolved",
                            $"Priority metadata resolution succeeded for torrent '{snapshot.Name}'.",
                            snapshot,
                            new { snapshot.PriorityMetadataAttemptsRemaining },
                            cancellationToken);
                    }


                    if (updatedSnapshot.CompletionCallbackState is TorrentCompletionCallbackState.PendingFinalization or
                        TorrentCompletionCallbackState.WaitingForFeedback)
                    {
                        pendingCallbackWork.Add(
                            new PendingCallbackWork(updatedSnapshot, observedFiles, finalizationResult, engineStopReady)
                        );
                    }
                }, cancellationToken);
            }

            snapshotPersistenceStopwatch.Stop();
            await durationDiagnostics.RecordIfSlowAsync(
                "storage",
                "torrent_snapshot_persistence_phase",
                snapshotPersistenceStopwatch.Elapsed,
                RuntimeOperationDurationDiagnostics.StorageSlowThreshold,
                "succeeded",
                details: new { ManagerCount = managers.Count }
            );

            var queueReconciliationStopwatch = System.Diagnostics.Stopwatch.StartNew();
            await ReconcileRuntimeQueueAsync(cancellationToken);
            queueReconciliationStopwatch.Stop();
            await durationDiagnostics.RecordIfSlowAsync(
                "engine",
                "queue_reconciliation_phase",
                queueReconciliationStopwatch.Elapsed,
                RuntimeOperationDurationDiagnostics.SynchronizationSlowThreshold,
                "succeeded",
                details: new { ManagerCount = managers.Count }
            );
            if (includeAutomaticRecovery)
            {
                var recoveryStopwatch = System.Diagnostics.Stopwatch.StartNew();
                await ProcessMetadataRecoveryAsync(runtimeSettings, now, cancellationToken);
                await ProcessDownloadRecoveryAsync(runtimeSettings, now, cancellationToken);
                recoveryStopwatch.Stop();
                await durationDiagnostics.RecordIfSlowAsync(
                    "monotorrent",
                    "automatic_recovery_phase",
                    recoveryStopwatch.Elapsed,
                    RuntimeOperationDurationDiagnostics.MonoTorrentSlowThreshold,
                    "succeeded",
                    details: new { ManagerCount = managers.Count }
                );
            }

            await WriteConnectionActivitySummariesAsync(now, managers, cancellationToken);

            return pendingCallbackWork;
        }
        finally
        {
            tickCache.Active = false;
            _tickSnapshotCache.Value = null;
        }
    }

    private async Task ProcessPendingCallbacksAsync(
        IReadOnlyList<PendingCallbackWork> pendingCallbackWork,
        CancellationToken cancellationToken)
    {
        if (pendingCallbackWork.Count == 0)
        {
            return;
        }

        var now             = DateTimeOffset.UtcNow;
        var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);

        foreach (var work in pendingCallbackWork)
        {
            await RunTorrentStepAsync(work.Snapshot.TorrentId, work.Snapshot.Name, "completion_callback", async () =>
            {
                if (!work.EngineStopReady)
                {
                    return;
                }

                var currentSnapshot =
                        await PreserveLatestPersistedCallbackProgressAsync(work.Snapshot, cancellationToken);
                TorrentCompletionFinalizationCheckResult? finalizationResult = null;
                if (currentSnapshot.CompletionCallbackState == TorrentCompletionCallbackState.PendingFinalization)
                {
                    finalizationResult = work.FinalizationResult;
                    var probeCompleted = finalizationResult is not null ||
                                         finalizationProbeCoordinator.TryTakeCompletedOrSchedule(
                                             currentSnapshot,
                                             runtimeSettings,
                                             work.ObservedFiles,
                                             out finalizationResult
                                         );
                    if (!probeCompleted)
                    {
                        return;
                    }

                    finalizationResult ??= TorrentCompletionFinalizationProbeCoordinator.CreateDeferredResult(
                        currentSnapshot,
                        work.ObservedFiles,
                        defaultDownloadRootPath: servicePaths.DownloadRootPath
                    );
                }
                var callbackStateBefore = currentSnapshot.CompletionCallbackState;
                if (!await completionCallbackProcessor.ProcessPendingAsync(
                            currentSnapshot, runtimeSettings, now, cancellationToken, finalizationResult
                        ))
                {
                    return;
                }

                // This runs outside the synchronization gate, so only callback columns are written; operator and engine
                // state changed meanwhile (pause, queue intent, removal) must not be overwritten by this older copy.
                currentSnapshot = await PreserveLatestPersistedCallbackProgressAsync(currentSnapshot, cancellationToken);
                await torrentStateStore.UpdateCompletionCallbackAsync(
                    currentSnapshot,
                    currentSnapshot.CompletionCallbackState != callbackStateBefore ? DateTimeOffset.UtcNow : null,
                    cancellationToken);
                var persistedAfterCallback = await torrentStateStore.GetAsync(currentSnapshot.TorrentId, cancellationToken);
                if (persistedAfterCallback is not null)
                {
                    await torrentHistoryService.ObserveSnapshotAsync(persistedAfterCallback, cancellationToken);
                }

                if (currentSnapshot.CompletionCallbackState != TorrentCompletionCallbackState.PendingFinalization)
                {
                    finalizationProbeCoordinator.Remove(currentSnapshot.TorrentId);
                }
            }, cancellationToken);
        }
    }

    private async Task ReconcileMetadataResolutionQueueAsync(
        IReadOnlyList<(TorrentSnapshot Snapshot, TorrentManager Manager)> managedTorrents,
        int maxActiveMetadataResolutions, int maxActiveDownloads, int metadataResolutionTimeSliceMinutes,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        var resolvedDownloadDemand = managedTorrents.Count(entry =>
            entry.Snapshot.DesiredState == TorrentDesiredState.Runnable &&
            entry.Snapshot.State is not ContractTorrentState.Completed and
                not ContractTorrentState.Error and not ContractTorrentState.Removed &&
            entry.Manager.HasMetadata && !entry.Manager.Complete);
        var effectiveMetadataResolutionLimit = TorrentDownloadAdmissionPolicy.CalculateMetadataResolutionLimit(
            maxActiveMetadataResolutions,
            maxActiveDownloads,
            resolvedDownloadDemand);

        var candidates = managedTorrents.Where(entry => entry.Snapshot.DesiredState == TorrentDesiredState.Runnable)
                                        .Where(entry => entry.Snapshot.State is not ContractTorrentState.Completed and
                                                 not ContractTorrentState.Error and not ContractTorrentState.Removed
                                         )
                                        .Where(entry => !entry.Manager.HasMetadata && !entry.Manager.Complete)
                                        .ToList();

        var waitingCandidates = candidates.Where(entry => !IsManagerRunning(entry.Manager)).ToList();
        var expiredActiveCandidates = candidates
                                     .Where(entry => IsManagerRunning(entry.Manager))
                                     .Where(entry => entry.Snapshot.MetadataResolutionAttemptStartedAtUtc is { } startedAt &&
                                              now - startedAt >= TimeSpan.FromMinutes(metadataResolutionTimeSliceMinutes))
                                     .OrderBy(entry => entry.Snapshot.MetadataResolutionAttemptStartedAtUtc)
                                     .ThenBy(entry => entry.Snapshot.AddedAtUtc)
                                     .ThenBy(entry => entry.Snapshot.TorrentId)
                                     .Take(waitingCandidates.Count)
                                     .ToList();

        foreach (var (snapshot, manager) in expiredActiveCandidates)
        {
            var currentSnapshot = await torrentStateStore.GetAsync(snapshot.TorrentId, cancellationToken);
            if (currentSnapshot is null || currentSnapshot.DesiredState != TorrentDesiredState.Runnable ||
                currentSnapshot.MetadataResolutionAttemptStartedAtUtc is not { } startedAt ||
                now - startedAt < TimeSpan.FromMinutes(metadataResolutionTimeSliceMinutes) ||
                manager.HasMetadata || manager.Complete || !IsManagerRunning(manager))
            {
                continue;
            }

            await EnsureManagerStoppedAsync(manager, cancellationToken);
            var queuedSnapshot = CreateQueuedSnapshot(CreateUpdatedSnapshot(currentSnapshot, manager, now), now);
            queuedSnapshot.MetadataResolutionAttemptStartedAtUtc = null;
            queuedSnapshot.MetadataResolutionLastYieldedAtUtc = now;
            await torrentStateStore.UpdateAsync(queuedSnapshot, cancellationToken);
            await torrentHistoryService.ObserveSnapshotAsync(queuedSnapshot, cancellationToken);

            snapshot.State = ContractTorrentState.Queued;
            snapshot.MetadataResolutionAttemptStartedAtUtc = null;
            snapshot.MetadataResolutionLastYieldedAtUtc = now;

            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level = ActivityLogLevel.Information,
                    Category = "engine",
                    EventType = "torrent.metadata.resolution_yielded",
                    Message = $"Metadata resolution for torrent '{snapshot.Name}' yielded its slot to queued work.",
                    TorrentId = snapshot.TorrentId,
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(new
                    {
                        snapshot.TorrentId,
                        TorrentName = snapshot.Name,
                        AttemptStartedAtUtc = startedAt,
                        YieldedAtUtc = now,
                        TimeSliceMinutes = metadataResolutionTimeSliceMinutes,
                    }),
                },
                cancellationToken);
        }

        candidates = candidates
                    .OrderBy(entry => IsManagerRunning(entry.Manager) ? 0 :
                        entry.Snapshot.MetadataResolutionLastYieldedAtUtc is null ? 1 : 2)
                    .ThenBy(entry => IsManagerRunning(entry.Manager) ?
                        entry.Snapshot.MetadataResolutionAttemptStartedAtUtc ?? entry.Snapshot.AddedAtUtc :
                        entry.Snapshot.MetadataResolutionLastYieldedAtUtc ?? entry.Snapshot.AddedAtUtc)
                    .ThenBy(entry => entry.Snapshot.AddedAtUtc)
                    .ThenBy(entry => entry.Snapshot.TorrentId)
                    .ToList();

        for (var index = 0; index < candidates.Count; index++)
        {
            var (snapshot, manager) = candidates[index];
            var currentSnapshot = await torrentStateStore.GetAsync(snapshot.TorrentId, cancellationToken);
            if (currentSnapshot is null || currentSnapshot.DesiredState == TorrentDesiredState.Paused ||
                currentSnapshot.State is ContractTorrentState.Completed or ContractTorrentState.Error or
                        ContractTorrentState.Removed)
            {
                continue;
            }

            if (index < effectiveMetadataResolutionLimit)
            {
                await EnsureManagerStartedAsync(manager, cancellationToken);

                var updatedSnapshot = CreateUpdatedSnapshot(currentSnapshot, manager, now);
                updatedSnapshot.State             =   ContractTorrentState.ResolvingMetadata;
                updatedSnapshot.ErrorMessage      =   null;
                updatedSnapshot.LastActivityAtUtc ??= now;
                updatedSnapshot.MetadataResolutionAttemptStartedAtUtc ??= now;
                await torrentStateStore.UpdateAsync(updatedSnapshot, cancellationToken);
                await torrentHistoryService.ObserveSnapshotAsync(updatedSnapshot, cancellationToken);
                continue;
            }

            if (IsManagerRunning(manager))
            {
                await EnsureManagerStoppedAsync(manager, cancellationToken);
            }

            var queuedSnapshot = CreateQueuedSnapshot(CreateUpdatedSnapshot(currentSnapshot, manager, now), now);
            queuedSnapshot.MetadataResolutionAttemptStartedAtUtc = null;
            await torrentStateStore.UpdateAsync(queuedSnapshot, cancellationToken);
            await torrentHistoryService.ObserveSnapshotAsync(queuedSnapshot, cancellationToken);
        }
    }

    private async Task ReconcileSeedingQueueAsync(
        IReadOnlyList<(TorrentSnapshot Snapshot, TorrentManager Manager)> managedTorrents,
        RuntimeSettingsSnapshot                                            runtimeSettings,
        DateTimeOffset                                                     now,
        CancellationToken                                                  cancellationToken)
    {
        var candidates = managedTorrents.Where(entry => entry.Snapshot.DesiredState == TorrentDesiredState.Runnable)
                                        .Where(entry => entry.Snapshot.State is not ContractTorrentState.Completed and
                                                 not ContractTorrentState.Error and not ContractTorrentState.Removed
                                         )
                                        .Where(entry => entry.Snapshot.CompletionCallbackState is not
                                             TorrentCompletionCallbackState.PendingFinalization and not
                                             TorrentCompletionCallbackState.WaitingForFeedback)
                                        .Where(entry => entry.Manager.HasMetadata && entry.Manager.Complete)
                                        .OrderBy(entry => entry.Snapshot.AddedAtUtc)
                                        .ThenBy(entry => entry.Snapshot.TorrentId)
                                        .ToList();

        foreach (var (snapshot, manager) in candidates)
        {
            await RunTorrentStepAsync(snapshot.TorrentId, snapshot.Name, "seeding", async () =>
            {
                var currentSnapshot = await ReadTickSnapshotAsync(snapshot.TorrentId, cancellationToken);
                if (currentSnapshot is null || currentSnapshot.DesiredState == TorrentDesiredState.Paused ||
                    currentSnapshot.State is ContractTorrentState.Completed or ContractTorrentState.Error or
                            ContractTorrentState.Removed)
                {
                    return;
                }

                await EnsureManagerStartedAsync(manager, cancellationToken);

                var previousCompletedAtUtc = currentSnapshot.CompletedAtUtc;
                var updatedSnapshot = CreateUpdatedSnapshot(currentSnapshot, manager, now);
                updatedSnapshot.State = ContractTorrentState.Seeding;
                var observedFiles = GetObservedFilePaths(manager);
                finalizationProbeCoordinator.TryTakeCompletedOrSchedule(
                    updatedSnapshot,
                    runtimeSettings,
                    observedFiles,
                    out var finalizationResult
                );
                updatedSnapshot = ApplyFileCompletionVisibilityIfNeeded(updatedSnapshot, manager, finalizationResult);
                if (updatedSnapshot.State == ContractTorrentState.Seeding)
                {
                    var seedingPolicyResult = await ApplySeedingPolicyIfNeededAsync(
                        updatedSnapshot,
                        manager,
                        now,
                        cancellationToken,
                        finalizationResult
                    );
                    updatedSnapshot = seedingPolicyResult.Snapshot;
                }

                var callbackFinalizationResult = ShouldEvaluateCompletionFinalization(
                    previousCompletedAtUtc,
                    updatedSnapshot
                )
                    ? finalizationResult ?? TorrentCompletionFinalizationProbeCoordinator.CreateDeferredResult(
                        updatedSnapshot,
                        observedFiles,
                        defaultDownloadRootPath: servicePaths.DownloadRootPath
                    )
                    : null;
                await completionCallbackProcessor.MarkPendingIfTriggeredAsync(
                    previousCompletedAtUtc,
                    updatedSnapshot,
                    runtimeSettings,
                    now,
                    cancellationToken,
                    callbackFinalizationResult
                );

                await SaveSnapshotAsync(updatedSnapshot, cancellationToken);
            }, cancellationToken);
        }
    }

    private async Task ReconcileDownloadQueueAsync(
        IReadOnlyList<(TorrentSnapshot Snapshot, TorrentManager Manager)> managedTorrents, int maxActiveDownloads,
        DateTimeOffset                                                    now, CancellationToken cancellationToken)
    {
        var candidates = managedTorrents.Where(entry => entry.Snapshot.DesiredState == TorrentDesiredState.Runnable)
                                        .Where(entry => entry.Snapshot.State is not ContractTorrentState.Completed and
                                                 not ContractTorrentState.Error and not ContractTorrentState.Removed
                                         )
                                        .Where(entry => entry.Manager.HasMetadata && !entry.Manager.Complete)
                                        .OrderBy(entry => entry.Snapshot.AddedAtUtc)
                                        .ThenBy(entry => entry.Snapshot.TorrentId)
                                        .ToList();

        for (var index = 0; index < candidates.Count; index++)
        {
            var (snapshot, manager) = candidates[index];
            var currentSnapshot = await torrentStateStore.GetAsync(snapshot.TorrentId, cancellationToken);
            if (currentSnapshot is null || currentSnapshot.DesiredState == TorrentDesiredState.Paused ||
                currentSnapshot.State is ContractTorrentState.Completed or ContractTorrentState.Error or
                        ContractTorrentState.Removed)
            {
                continue;
            }

            if (index < maxActiveDownloads)
            {
                await EnsureManagerStartedAsync(manager, cancellationToken);

                var updatedSnapshot = CreateUpdatedSnapshot(currentSnapshot, manager, now);
                if (updatedSnapshot.State == ContractTorrentState.Queued && IsManagerRunning(manager))
                {
                    updatedSnapshot.ErrorMessage = null;
                }

                await torrentStateStore.UpdateAsync(updatedSnapshot, cancellationToken);
                await torrentHistoryService.ObserveSnapshotAsync(updatedSnapshot, cancellationToken);
                continue;
            }

            if (IsManagerRunning(manager))
            {
                await EnsureManagerStoppedAsync(manager, cancellationToken);
            }

            var queuedSnapshot = CreateQueuedSnapshot(CreateUpdatedSnapshot(currentSnapshot, manager, now), now);
            await torrentStateStore.UpdateAsync(queuedSnapshot, cancellationToken);
            await torrentHistoryService.ObserveSnapshotAsync(queuedSnapshot, cancellationToken);
        }
    }

    private TorrentSnapshot CreateUpdatedSnapshot(
        TorrentSnapshot existing,
        TorrentManager manager,
        DateTimeOffset now,
        bool preserveActiveDownloadAttemptWhenStopped = false)
    {
        var state = MapState(manager, existing.State, existing.DesiredState);
        var totalBytes = manager.HasMetadata ? manager.Torrent?.Size ?? existing.TotalBytes :
                existing.TotalBytes                                  ?? manager.MagnetLink?.Size;
        var savePath        = MonoTorrentSavePathNormalizer.Normalize(manager.SavePath, existing.Name);
        var downloadedBytes = CalculateDownloadedBytes(totalBytes, manager.Progress, existing.DownloadedBytes);
        var uploadedBytes = CalculateUploadedBytes(
            existing.TorrentId, existing.UploadedBytes, manager.Monitor.DataBytesSent
        );

        if (manager.HasMetadata && state == ContractTorrentState.ResolvingMetadata)
        {
            state = manager.Complete ? ContractTorrentState.Seeding : ContractTorrentState.Downloading;
        }

        var downloadActivityState = ResolveDownloadActivityState(
            existing, manager, totalBytes, downloadedBytes,
            preserveActiveDownloadAttemptWhenStopped);
        var progressClock = TorrentDownloadProgressClock.Evaluate(
            existing, downloadedBytes, downloadActivityState, now);

        return new TorrentSnapshot
        {
            TorrentId                         = existing.TorrentId,
            Name                              = string.IsNullOrWhiteSpace(manager.Name) ? existing.Name : manager.Name,
            CategoryKey                       = existing.CategoryKey,
            CompletionCallbackLabel           = existing.CompletionCallbackLabel,
            InvokeCompletionCallback          = existing.InvokeCompletionCallback,
            CompletionCallbackState           = existing.CompletionCallbackState,
            CompletionCallbackPendingSinceUtc = existing.CompletionCallbackPendingSinceUtc,
            CompletionCallbackInvokedAtUtc    = existing.CompletionCallbackInvokedAtUtc,
            CompletionCallbackLastError       = existing.CompletionCallbackLastError,
            CompletionCallbackFeedbackReceivedAtUtc = existing.CompletionCallbackFeedbackReceivedAtUtc,
            CompletionCallbackFeedbackJson = existing.CompletionCallbackFeedbackJson,
            State                             = state,
            DesiredState                      = existing.DesiredState,
            MagnetUri                         = existing.MagnetUri,
            InfoHash                          = manager.InfoHashes.V1OrV2.ToHex().ToUpperInvariant(),
            DownloadRootPath                  = existing.DownloadRootPath,
            SavePath                          = savePath,
            ProgressPercent                   = manager.Progress,
            DownloadedBytes                   = downloadedBytes,
            UploadedBytes                     = uploadedBytes,
            TotalBytes                        = totalBytes,
            DownloadRateBytesPerSecond        = manager.Monitor.DownloadRate,
            UploadRateBytesPerSecond          = manager.Monitor.UploadRate,
            TrackerCount                      = CountTrackers(manager),
            ConnectedPeerCount                = manager.OpenConnections,
            AddedAtUtc                        = existing.AddedAtUtc,
            OrdinaryQueueOrder                = existing.OrdinaryQueueOrder,
            PriorityQueueOrder                = existing.PriorityQueueOrder,
            IsQueueHeld                       = existing.IsQueueHeld,
            CompletedAtUtc = ResolveCompletedAtUtc(
                existing.CompletedAtUtc, state, now
            ),
            SeedingStartedAtUtc = ResolveSeedingStartedAtUtc(existing.SeedingStartedAtUtc, state, now),
            SeedingPolicyAppliedAtUtc = existing.SeedingPolicyAppliedAtUtc,
            DownloadColdSinceUtc = existing.DownloadColdSinceUtc,
            DownloadNoProgressStartedAtUtc = progressClock.NoProgressStartedAtUtc,
            DownloadLastYieldedAtUtc = existing.DownloadLastYieldedAtUtc,
            IsDownloadYielded = progressClock.IsDownloadYielded,
            MetadataResolutionAttemptStartedAtUtc = manager.HasMetadata ? null :
                    existing.MetadataResolutionAttemptStartedAtUtc,
            MetadataResolutionLastYieldedAtUtc = manager.HasMetadata ? null :
                    existing.MetadataResolutionLastYieldedAtUtc,
            LastActivityAtUtc   = existing.LastActivityAtUtc,
            ErrorMessage        = manager.Error?.Reason.ToString() ?? existing.ErrorMessage,
        };
    }

    private static TorrentSnapshot CreateRecoveredCompletedSnapshot(TorrentSnapshot existing,
        TorrentSnapshot updated, DateTimeOffset now)
    {
        updated.State                             = ContractTorrentState.Completed;
        updated.ProgressPercent                   = Math.Max(100d, existing.ProgressPercent);
        updated.DownloadedBytes                   = CalculateRecoveredCompletedDownloadedBytes(existing);
        updated.TotalBytes                        = existing.TotalBytes ?? updated.TotalBytes;
        updated.ConnectedPeerCount                = 0;
        updated.DownloadRateBytesPerSecond        = 0;
        updated.UploadRateBytesPerSecond          = 0;
        updated.CompletedAtUtc                    = existing.CompletedAtUtc ?? existing.SeedingStartedAtUtc ?? now;
        updated.SeedingStartedAtUtc               = existing.SeedingStartedAtUtc;
        updated.LastActivityAtUtc                 = now;
        updated.ErrorMessage                      = null;
        return updated;
    }

    private static TorrentSnapshot CreateReadProjectedSnapshot(TorrentSnapshot existing, TorrentManager manager)
    {
        var state = MapState(manager, existing.State, existing.DesiredState);
        var totalBytes = manager.HasMetadata ? manager.Torrent?.Size ?? existing.TotalBytes :
                existing.TotalBytes                                  ?? manager.MagnetLink?.Size;

        if (manager.HasMetadata && state == ContractTorrentState.ResolvingMetadata)
        {
            state = manager.Complete ? ContractTorrentState.Seeding : ContractTorrentState.Downloading;
        }

        var projectedSnapshot = new TorrentSnapshot
        {
            TorrentId = existing.TorrentId,
            Name = string.IsNullOrWhiteSpace(manager.Name) ? existing.Name : manager.Name,
            CategoryKey = existing.CategoryKey,
            CompletionCallbackLabel = existing.CompletionCallbackLabel,
            InvokeCompletionCallback = existing.InvokeCompletionCallback,
            CompletionCallbackState = existing.CompletionCallbackState,
            CompletionCallbackPendingSinceUtc = existing.CompletionCallbackPendingSinceUtc,
            CompletionCallbackInvokedAtUtc = existing.CompletionCallbackInvokedAtUtc,
            CompletionCallbackLastError = existing.CompletionCallbackLastError,
            CompletionCallbackFeedbackReceivedAtUtc = existing.CompletionCallbackFeedbackReceivedAtUtc,
            CompletionCallbackFeedbackJson = existing.CompletionCallbackFeedbackJson,
            State = state,
            DesiredState = existing.DesiredState,
            MagnetUri = existing.MagnetUri,
            InfoHash = manager.InfoHashes.V1OrV2.ToHex().ToUpperInvariant(),
            DownloadRootPath = existing.DownloadRootPath,
            SavePath = MonoTorrentSavePathNormalizer.Normalize(manager.SavePath, existing.Name),
            ProgressPercent = manager.Progress,
            DownloadedBytes = CalculateDownloadedBytes(totalBytes, manager.Progress, existing.DownloadedBytes),
            UploadedBytes = existing.UploadedBytes,
            TotalBytes = totalBytes,
            DownloadRateBytesPerSecond = manager.Monitor.DownloadRate,
            UploadRateBytesPerSecond = manager.Monitor.UploadRate,
            TrackerCount = CountTrackers(manager),
            ConnectedPeerCount = manager.OpenConnections,
            AddedAtUtc = existing.AddedAtUtc,
            OrdinaryQueueOrder = existing.OrdinaryQueueOrder,
            PriorityQueueOrder = existing.PriorityQueueOrder,
            IsQueueHeld = existing.IsQueueHeld,
            CompletedAtUtc = existing.CompletedAtUtc,
            SeedingStartedAtUtc = existing.SeedingStartedAtUtc,
            SeedingPolicyAppliedAtUtc = existing.SeedingPolicyAppliedAtUtc,
            DownloadColdSinceUtc = existing.DownloadColdSinceUtc,
            DownloadNoProgressStartedAtUtc = existing.DownloadNoProgressStartedAtUtc,
            DownloadLastYieldedAtUtc = existing.DownloadLastYieldedAtUtc,
            IsDownloadYielded = existing.IsDownloadYielded,
            MetadataResolutionAttemptStartedAtUtc = existing.MetadataResolutionAttemptStartedAtUtc,
            MetadataResolutionLastYieldedAtUtc = existing.MetadataResolutionLastYieldedAtUtc,
            LastActivityAtUtc = existing.LastActivityAtUtc,
            ErrorMessage = state == ContractTorrentState.Error ?
                    manager.Error?.Reason.ToString() ?? existing.ErrorMessage : null,
        };

        if (ShouldPreservePersistedCompletion(existing, manager))
        {
            projectedSnapshot = CreateRecoveredCompletedSnapshot(
                existing, projectedSnapshot,
                existing.LastActivityAtUtc ?? existing.CompletedAtUtc ?? DateTimeOffset.UtcNow
            );
        }
        if (state is ContractTorrentState.Paused or ContractTorrentState.Queued or ContractTorrentState.Completed or
            ContractTorrentState.Error)
        {
            projectedSnapshot.ConnectedPeerCount         = 0;
            projectedSnapshot.DownloadRateBytesPerSecond = 0;
            projectedSnapshot.UploadRateBytesPerSecond   = 0;
        }

        return existing.State == ContractTorrentState.WaitingForFileCompletion
            ? ApplyFileCompletionVisibilityIfNeeded(projectedSnapshot, manager, finalizationResult: null)
            : projectedSnapshot;
    }

    private static TorrentSnapshot CreateQueuedSnapshot(
        TorrentSnapshot snapshot,
        DateTimeOffset now,
        bool preserveDownloadAttempt = false)
    {
        snapshot.DesiredState               = TorrentDesiredState.Runnable;
        snapshot.State                      = ContractTorrentState.Queued;
        snapshot.ConnectedPeerCount         = 0;
        snapshot.DownloadRateBytesPerSecond = 0;
        snapshot.UploadRateBytesPerSecond   = 0;
        snapshot.LastActivityAtUtc          = now;
        if (!preserveDownloadAttempt)
        {
            snapshot.DownloadNoProgressStartedAtUtc = null;
            snapshot.IsDownloadYielded = false;
        }
        return snapshot;
    }

    private void RegisterManager(Guid torrentId, TorrentManager manager)
    {
        _torrentIdsByManager[manager] = torrentId;
        bool firstObservation;
        lock (_observedTorrentIdsLock)
        {
            firstObservation = _observedTorrentIds.Add(torrentId);
        }

        if (!firstObservation)
        {
            return;
        }

        manager.TorrentStateChanged += (_, eventArgs) => _ = HandleTorrentStateChangedAsync(torrentId, eventArgs);
        manager.PeersFound          += (_, eventArgs) => _ = HandlePeersFoundAsync(torrentId, eventArgs);
        manager.PeerConnected       += (_, eventArgs) => _ = HandlePeerConnectedAsync(torrentId, eventArgs);
        manager.PeerDisconnected    += (_, eventArgs) => _ = HandlePeerDisconnectedAsync(torrentId, eventArgs);
        manager.ConnectionAttemptFailed +=
                (_, eventArgs) => _ = HandleConnectionAttemptFailedAsync(torrentId, eventArgs);
    }

    private async Task HandleTorrentStateChangedAsync(Guid torrentId, TorrentStateChangedEventArgs eventArgs)
    {
        try
        {
            var snapshot = await torrentStateStore.GetAsync(torrentId, CancellationToken.None);

            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level = ActivityLogLevel.Information,
                    Category = "engine",
                    EventType = "torrent.engine.state_changed",
                    Message = $"Torrent engine state changed from '{eventArgs.OldState}' to '{eventArgs.NewState}'.",
                    TorrentId = torrentId,
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(
                        new
                        {
                            OldState = eventArgs.OldState.ToString(),
                            NewState = eventArgs.NewState.ToString(),
                            ContractState = MapState(
                                        eventArgs.TorrentManager, snapshot?.State ?? ContractTorrentState.Queued,
                                        snapshot?.DesiredState                    ?? TorrentDesiredState.Runnable
                                    )
                                   .ToString(),
                            eventArgs.TorrentManager.HasMetadata,
                            ProgressPercent = eventArgs.TorrentManager.Progress,
                        }
                    ),
                }, CancellationToken.None
            );
        }
        catch (Exception)
        {
            // State-change rows are informational; a failed read or write here must not fault the MonoTorrent event.
        }
    }

    private Task HandlePeersFoundAsync(Guid torrentId, PeersAddedEventArgs eventArgs)
    {
        var now = DateTimeOffset.UtcNow;
        _connectionActivitySummaries.RegisterPeersFound(torrentId, now, eventArgs.NewPeers);
        return Task.CompletedTask;
    }

    private Task HandlePeerConnectedAsync(Guid torrentId, PeerConnectedEventArgs eventArgs)
    {
        var now = DateTimeOffset.UtcNow;
        _connectionActivitySummaries.RegisterPeerConnected(torrentId, now);
        NoteMetadataDiscoveryActivity(torrentId, now);
        return Task.CompletedTask;
    }

    private Task HandlePeerDisconnectedAsync(Guid torrentId, PeerDisconnectedEventArgs eventArgs)
    {
        _connectionActivitySummaries.RegisterPeerDisconnected(torrentId, DateTimeOffset.UtcNow);
        return Task.CompletedTask;
    }

    private async Task WriteCacheAuditAsync(string cacheDirectory, CancellationToken cancellationToken)
    {
        try
        {
            var audit = MonoTorrentCacheInspector.Inspect(cacheDirectory, DateTimeOffset.UtcNow);
            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level = ActivityLogLevel.Information,
                    Category = "runtime",
                    EventType = "runtime.monotorrent.cache_audit",
                    Message = "MonoTorrent cache inventory completed.",
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(audit),
                }, cancellationToken
            );
        }
        catch (Exception exception)
        {
            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level = ActivityLogLevel.Warning,
                    Category = "runtime",
                    EventType = "runtime.monotorrent.cache_audit_failed",
                    Message = $"MonoTorrent cache inventory failed: {exception.Message}",
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(
                        new
                        {
                            CacheDirectory = cacheDirectory,
                            ExceptionType = exception.GetType().FullName,
                        }
                    ),
                }, cancellationToken
            );
        }
    }

    private async Task ProcessMetadataRecoveryAsync(RuntimeSettingsSnapshot runtimeSettings, DateTimeOffset now,
        CancellationToken                                                   cancellationToken)
    {
        var managedTorrents = await GetManagedTorrentsAsync(cancellationToken);

        foreach (var (snapshot, manager) in managedTorrents)
        {
            await RunTorrentStepAsync(snapshot.TorrentId, snapshot.Name, "metadata_recovery", async () =>
            {
                var currentSnapshot = await ReadTickSnapshotAsync(snapshot.TorrentId, cancellationToken);
                if (currentSnapshot is null)
                {
                    return;
                }

                metadataResetCoordinator.TryTakeCompleted(currentSnapshot.TorrentId, out _);

                if (currentSnapshot.DesiredState != TorrentDesiredState.Runnable)
                {
                    ResetMetadataRecoveryState(currentSnapshot.TorrentId);
                    _metadataRecoveryAttemptCounts.TryRemove(currentSnapshot.TorrentId, out _);
                    return;
                }

                var isResolvingMetadata = currentSnapshot.State == ContractTorrentState.ResolvingMetadata &&
                        !manager.HasMetadata && !manager.Complete;
                var recoveryState = _metadataRecoveryStates.GetOrAdd(
                    currentSnapshot.TorrentId, _ => new TorrentMetadataRecoveryState()
                );
                recoveryState.Observe(now, isResolvingMetadata, manager.HasMetadata || manager.Complete);

                if (!isResolvingMetadata)
                {
                    ResetMetadataRecoveryState(currentSnapshot.TorrentId);
                    _metadataRecoveryAttemptCounts.TryRemove(currentSnapshot.TorrentId, out _);
                    return;
                }

                var decision = recoveryState.Evaluate(
                    now, runtimeSettings.MetadataRefreshStaleSeconds, runtimeSettings.MetadataRefreshRestartDelaySeconds
                );

                switch (decision.Action)
                {
                    case MetadataRecoveryAction.Refresh:
                        await ExecuteRecoveryActionAsync(
                            "metadata", decision.Action.ToString(), currentSnapshot, _metadataRecoveryAttemptCounts,
                            async () => await RequestMetadataDiscoveryRefreshAsync(
                                currentSnapshot, manager, now, "automatic_stale_metadata", cancellationToken,
                                decision
                            ),
                            decision
                        );
                    break;
                    case MetadataRecoveryAction.Restart:
                        await ExecuteRecoveryActionAsync(
                            "metadata", decision.Action.ToString(), currentSnapshot, _metadataRecoveryAttemptCounts,
                            async () => await RestartMetadataResolutionAsync(
                                currentSnapshot, manager, now, runtimeSettings, cancellationToken,
                                decision
                            ),
                            decision
                        );
                    break;
                    case MetadataRecoveryAction.Reset:
                        metadataResetCoordinator.TryTakeCompletedOrSchedule(
                            currentSnapshot.TorrentId,
                            currentSnapshot.Name,
                            TimeSpan.FromSeconds(runtimeSettings.AutomaticMetadataResetStuckThresholdSeconds),
                            async backgroundCancellationToken => await ExecuteRecoveryActionAsync(
                                "metadata",
                                decision.Action.ToString(),
                                currentSnapshot,
                                _metadataRecoveryAttemptCounts,
                                async () => await ResetMetadataResolutionAsync(
                                    currentSnapshot,
                                    manager,
                                    now,
                                    runtimeSettings,
                                    backgroundCancellationToken,
                                    decision),
                                decision),
                            _backgroundOperationCts.Token,
                            out _
                        );
                    break;
                }
            }, cancellationToken);
        }
    }

    private async Task ProcessDownloadRecoveryAsync(RuntimeSettingsSnapshot runtimeSettings, DateTimeOffset now,
        CancellationToken                                                   cancellationToken)
    {
        var managedTorrents = await GetManagedTorrentsAsync(cancellationToken);

        foreach (var (snapshot, manager) in managedTorrents)
        {
            await RunTorrentStepAsync(snapshot.TorrentId, snapshot.Name, "download_recovery", async () =>
            {
                var currentSnapshot = await ReadTickSnapshotAsync(snapshot.TorrentId, cancellationToken);
                if (currentSnapshot is null)
                {
                    return;
                }

                if (currentSnapshot.DesiredState != TorrentDesiredState.Runnable)
                {
                    ResetDownloadRecoveryState(currentSnapshot.TorrentId);
                    _downloadRecoveryAttemptCounts.TryRemove(currentSnapshot.TorrentId, out _);
                    if (currentSnapshot.DownloadColdSinceUtc is not null)
                    {
                        currentSnapshot.DownloadColdSinceUtc = null;
                        await SaveSnapshotAsync(currentSnapshot, cancellationToken, observeHistory: false);
                    }
                    return;
                }

                var isTrackedDownload = currentSnapshot.State == ContractTorrentState.Downloading &&
                        manager.HasMetadata && !manager.Complete;
                var recoveryState = _downloadRecoveryStates.GetOrAdd(
                    currentSnapshot.TorrentId,
                    _ => new TorrentDownloadRecoveryState(
                        currentSnapshot.DownloadColdSinceUtc,
                        currentSnapshot.DownloadedBytes
                    )
                );

                if (!isTrackedDownload)
                {
                    if (currentSnapshot.State == ContractTorrentState.Queued && manager.HasMetadata && !manager.Complete)
                    {
                        recoveryState.Suspend(now);
                    }
                    else
                    {
                        ResetDownloadRecoveryState(currentSnapshot.TorrentId);
                        _downloadRecoveryAttemptCounts.TryRemove(currentSnapshot.TorrentId, out _);
                        if (currentSnapshot.DownloadColdSinceUtc is not null)
                        {
                            currentSnapshot.DownloadColdSinceUtc = null;
                            await SaveSnapshotAsync(currentSnapshot, cancellationToken, observeHistory: false);
                        }
                    }

                    return;
                }

                recoveryState.Observe(
                    now, true, currentSnapshot.DownloadedBytes,
                    currentSnapshot.DownloadRateBytesPerSecond, manager.OpenConnections
                );

                var coldSinceUtc = recoveryState.GetColdSinceUtc();
                if (currentSnapshot.DownloadColdSinceUtc != coldSinceUtc)
                {
                    currentSnapshot.DownloadColdSinceUtc = coldSinceUtc;
                    await SaveSnapshotAsync(currentSnapshot, cancellationToken, observeHistory: false);
                }

                var decision = recoveryState.Evaluate(
                    now, runtimeSettings.MetadataRefreshStaleSeconds, runtimeSettings.MetadataRefreshRestartDelaySeconds,
                    runtimeSettings.ColdDownloadRecoveryThresholdMinutes,
                    runtimeSettings.ColdDownloadRecoveryIntervalMinutes
                );

                switch (decision.Action)
                {
                    case DownloadRecoveryAction.Refresh:
                        await ExecuteRecoveryActionAsync(
                            "download", decision.Action.ToString(), currentSnapshot, _downloadRecoveryAttemptCounts,
                            async () => await RequestDownloadPeerRefreshAsync(
                                currentSnapshot, manager, now, "automatic_stale_download", cancellationToken,
                                decision
                            ),
                            decision
                        );
                    break;
                    case DownloadRecoveryAction.Restart:
                        await ExecuteRecoveryActionAsync(
                            "download", decision.Action.ToString(), currentSnapshot, _downloadRecoveryAttemptCounts,
                            async () => await RestartDownloadPeerRecoveryAsync(
                                currentSnapshot, manager, now, runtimeSettings, cancellationToken,
                                decision
                            ),
                            decision
                        );
                    break;
                }
            }, cancellationToken);
        }
    }

    private async Task<bool> QueuePeerDiscoveryAnnounceAsync(
        TorrentManager manager,
        CancellationToken cancellationToken)
    {
        await EnsureManagerStartedAsync(manager, cancellationToken);
        var torrentId = GetTorrentId(manager) ?? throw new InvalidOperationException(
            $"MonoTorrent manager '{manager.Name}' is not registered."
        );
        var usedTrackerAnnounce = manager.TrackerManager is not null && CountTrackers(manager) > 0;
        var completionSource = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        if (!_peerDiscoveryAnnounceTasks.TryAdd(torrentId, completionSource.Task))
        {
            return usedTrackerAnnounce;
        }

        _ = Task.Run(
            async () =>
            {
                try
                {
                    await RunPeerDiscoveryAnnounceInBackgroundAsync(
                        torrentId,
                        manager,
                        usedTrackerAnnounce,
                        _backgroundOperationCts.Token
                    );
                }
                finally
                {
                    completionSource.TrySetResult();
                    _peerDiscoveryAnnounceTasks.TryRemove(torrentId, out _);
                }
            },
            CancellationToken.None
        );

        return usedTrackerAnnounce;
    }

    private async Task RunPeerDiscoveryAnnounceInBackgroundAsync(
        Guid torrentId,
        TorrentManager manager,
        bool usedTrackerAnnounce,
        CancellationToken cancellationToken)
    {
        try
        {
            await MeasureMonoTorrentOperationAsync(
                "manager_dht_announce",
                torrentId,
                manager.Name,
                async () => await manager.DhtAnnounceAsync()
            );

            if (!usedTrackerAnnounce)
            {
                return;
            }

            using var timeoutCts = new CancellationTokenSource(RecoveryTrackerAnnounceTimeout);
            using var linkedCts = CancellationTokenSource.CreateLinkedTokenSource(
                cancellationToken,
                timeoutCts.Token
            );
            try
            {
                await MeasureMonoTorrentOperationAsync(
                    "manager_tracker_announce",
                    torrentId,
                    manager.Name,
                    async () => await manager.TrackerManager!.AnnounceAsync(TorrentEvent.Started, linkedCts.Token)
                );
            }
            catch (OperationCanceledException) when (timeoutCts.IsCancellationRequested &&
                                                      !cancellationToken.IsCancellationRequested)
            {
                await activityLogService.TryWriteActivityLogAsync(
                    new ActivityLogWriteRequest
                    {
                        Level = ActivityLogLevel.Warning,
                        Category = "runtime",
                        EventType = "runtime.recovery.announce_timed_out",
                        Message = $"Recovery tracker announce for torrent '{manager.Name}' exceeded the time limit.",
                        TorrentId = torrentId,
                        ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                        DetailsJson = JsonSerializer.Serialize(
                            new
                            {
                                TimeoutMilliseconds = RecoveryTrackerAnnounceTimeout.TotalMilliseconds,
                                TorrentId = torrentId,
                                TorrentName = manager.Name,
                            }
                        ),
                    }, CancellationToken.None
                );
            }
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
        }
        catch (Exception exception)
        {
            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level = ActivityLogLevel.Warning,
                    Category = "runtime",
                    EventType = "runtime.recovery.announce_failed",
                    Message = $"Background recovery announce failed for torrent '{manager.Name}'.",
                    TorrentId = torrentId,
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(
                        new
                        {
                            TorrentId = torrentId,
                            TorrentName = manager.Name,
                            Error = exception.Message,
                        }
                    ),
                }, CancellationToken.None
            );
        }
    }

    private async Task StopBackgroundOperationsAsync(
        TimeSpan timeout,
        ICollection<MonoTorrentSuspensionFailure> failures)
    {
        var deadline = DateTimeOffset.UtcNow.Add(timeout);
        _backgroundOperationCts.Cancel();
        if (!await managerStopCoordinator.DrainAsync(GetRemainingTimeout(deadline)))
        {
            failures.Add(
                new MonoTorrentSuspensionFailure(
                    "drain_manager_stops",
                    "Background completion manager stops did not finish before the suspension deadline."
                )
            );
        }
        if (!await metadataResetCoordinator.DrainAsync(GetRemainingTimeout(deadline)))
        {
            failures.Add(
                new MonoTorrentSuspensionFailure(
                    "drain_metadata_resets",
                    "Background metadata resets did not finish before the suspension deadline."
                )
            );
        }
        if (!await finalizationProbeCoordinator.DrainAsync(GetRemainingTimeout(deadline)))
        {
            failures.Add(
                new MonoTorrentSuspensionFailure(
                    "drain_finalization_probes",
                    "Background finalization probes did not finish before the suspension deadline."
                )
            );
        }
        var backgroundTasks = _peerDiscoveryAnnounceTasks.Values.ToArray();
        if (backgroundTasks.Length == 0)
        {
            return;
        }

        try
        {
            await Task.WhenAll(backgroundTasks).WaitAsync(GetRemainingTimeout(deadline));
        }
        catch (Exception exception) when (exception is OperationCanceledException or TimeoutException)
        {
            failures.Add(
                new MonoTorrentSuspensionFailure(
                    "drain_recovery_announces",
                    "Background recovery announces did not finish before the suspension deadline."
                )
            );
        }
    }

    private static TimeSpan GetRemainingTimeout(DateTimeOffset deadline)
    {
        var remaining = deadline - DateTimeOffset.UtcNow;
        return remaining > TimeSpan.Zero ? remaining : TimeSpan.Zero;
    }

    private async Task RequestMetadataDiscoveryRefreshAsync(TorrentSnapshot snapshot, TorrentManager manager,
        DateTimeOffset now, string origin, CancellationToken cancellationToken,
        TorrentMetadataRecoveryDecision? decision = null)
    {
        var recoveryState = _metadataRecoveryStates.GetOrAdd(
            snapshot.TorrentId, _ => new TorrentMetadataRecoveryState()
        );
        var trackerCount        = CountTrackers(manager);
        var usedTrackerAnnounce = await QueuePeerDiscoveryAnnounceAsync(manager, cancellationToken);

        recoveryState.MarkRefresh(now);

        await activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level             = ActivityLogLevel.Information,
                Category          = "engine",
                EventType         = "torrent.metadata.refresh_requested",
                Message           = $"Requested metadata discovery refresh ({origin}).",
                TorrentId         = snapshot.TorrentId,
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(
                    new
                    {
                        Origin = origin,
                        snapshot.State,
                        manager.OpenConnections,
                        TrackerCount        = trackerCount,
                        UsedDhtAnnounce     = true,
                        UsedTrackerAnnounce = usedTrackerAnnounce,
                        runtimeSettings = decision is null ? null : new
                        {
                            decision.Value.ResolvingSinceUtc,
                            decision.Value.LastDiscoveryActivityAtUtc,
                            decision.Value.LastRefreshAtUtc,
                            decision.Value.LastRestartAtUtc,
                            decision.Value.LastResetAtUtc,
                            decision.Value.StaleSinceUtc,
                            decision.Value.RecoveryCycle,
                            decision.Value.BackoffMultiplier,
                            decision.Value.EffectiveStaleSeconds,
                            decision.Value.EffectiveRestartDelaySeconds,
                        },
                    }
                ),
            }, cancellationToken
        );
    }

    private async Task RestartMetadataResolutionAsync(TorrentSnapshot snapshot, TorrentManager manager,
        DateTimeOffset now, RuntimeSettingsSnapshot runtimeSettings, CancellationToken cancellationToken,
        TorrentMetadataRecoveryDecision decision)
    {
        var recoveryState = _metadataRecoveryStates.GetOrAdd(
            snapshot.TorrentId, _ => new TorrentMetadataRecoveryState()
        );
        recoveryState.MarkRestart(now);

        await activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level             = ActivityLogLevel.Warning,
                Category          = "engine",
                EventType         = "torrent.metadata.restart_requested",
                Message           = "Restarting metadata resolution after a stale discovery window.",
                TorrentId         = snapshot.TorrentId,
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(
                    new
                    {
                        snapshot.State,
                        manager.OpenConnections,
                        decision.ResolvingSinceUtc,
                        decision.LastDiscoveryActivityAtUtc,
                        decision.LastRefreshAtUtc,
                        decision.LastRestartAtUtc,
                        decision.LastResetAtUtc,
                        decision.StaleSinceUtc,
                        decision.RecoveryCycle,
                        decision.BackoffMultiplier,
                        decision.EffectiveStaleSeconds,
                        decision.EffectiveRestartDelaySeconds,
                        runtimeSettings.MetadataRefreshStaleSeconds,
                        runtimeSettings.MetadataRefreshRestartDelaySeconds,
                    }
                ),
            }, cancellationToken
        );

        await EnsureManagerStoppedAsync(manager, cancellationToken);
        await EnsureManagerStartedAsync(manager, cancellationToken);
        await RequestMetadataDiscoveryRefreshAsync(
            snapshot, manager, now, "automatic_stale_restart", cancellationToken,
            decision
        );
    }

    private async Task RequestDownloadPeerRefreshAsync(TorrentSnapshot snapshot, TorrentManager manager,
        DateTimeOffset now, string origin, CancellationToken cancellationToken,
        TorrentDownloadRecoveryDecision? decision = null)
    {
        var recoveryState = _downloadRecoveryStates.GetOrAdd(
            snapshot.TorrentId, _ => new TorrentDownloadRecoveryState()
        );
        var trackerCount        = CountTrackers(manager);
        var usedTrackerAnnounce = await QueuePeerDiscoveryAnnounceAsync(manager, cancellationToken);

        recoveryState.MarkRefresh(now);

        await activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level             = ActivityLogLevel.Information,
                Category          = "engine",
                EventType         = "torrent.download.refresh_requested",
                Message           = $"Requested download peer refresh ({origin}).",
                TorrentId         = snapshot.TorrentId,
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(
                    new
                    {
                        Origin = origin,
                        snapshot.State,
                        snapshot.DownloadedBytes,
                        snapshot.DownloadRateBytesPerSecond,
                        manager.OpenConnections,
                        TrackerCount        = trackerCount,
                        UsedDhtAnnounce     = true,
                        UsedTrackerAnnounce = usedTrackerAnnounce,
                        decision = decision is null ? null : new
                        {
                            decision.Value.DownloadingSinceUtc,
                            decision.Value.LastUsefulActivityAtUtc,
                            decision.Value.LastActionAtUtc,
                            LastRecoveryAction = decision.Value.LastRecoveryAction.ToString(),
                            decision.Value.StaleSinceUtc,
                            decision.Value.RecoveryCycle,
                            decision.Value.BackoffMultiplier,
                            decision.Value.EffectiveStaleSeconds,
                            decision.Value.EffectiveRestartDelaySeconds,
                            decision.Value.LongColdMode,
                            decision.Value.LongColdSinceUtc,
                            decision.Value.EffectiveRecoveryIntervalMinutes,
                        },
                    }
                ),
            }, cancellationToken
        );
    }

    private async Task RestartDownloadPeerRecoveryAsync(TorrentSnapshot snapshot, TorrentManager manager,
        DateTimeOffset now, RuntimeSettingsSnapshot runtimeSettings, CancellationToken cancellationToken,
        TorrentDownloadRecoveryDecision decision)
    {
        var recoveryState = _downloadRecoveryStates.GetOrAdd(
            snapshot.TorrentId, _ => new TorrentDownloadRecoveryState()
        );
        recoveryState.MarkRestart(now);

        await EnsureManagerStoppedAsync(manager, cancellationToken);
        await EnsureManagerStartedAsync(manager, cancellationToken);

        var trackerCount        = CountTrackers(manager);
        var usedTrackerAnnounce = await QueuePeerDiscoveryAnnounceAsync(manager, cancellationToken);

        await activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level             = ActivityLogLevel.Warning,
                Category          = "engine",
                EventType         = "torrent.download.restart_requested",
                Message           = "Restarting a stalled download after a zero-peer stale window.",
                TorrentId         = snapshot.TorrentId,
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(
                    new
                    {
                        snapshot.State,
                        snapshot.DownloadedBytes,
                        snapshot.DownloadRateBytesPerSecond,
                        manager.OpenConnections,
                        TrackerCount        = trackerCount,
                        UsedDhtAnnounce     = true,
                        UsedTrackerAnnounce = usedTrackerAnnounce,
                        decision.DownloadingSinceUtc,
                        decision.LastUsefulActivityAtUtc,
                        decision.LastActionAtUtc,
                        LastRecoveryAction = decision.LastRecoveryAction.ToString(),
                        decision.StaleSinceUtc,
                        decision.RecoveryCycle,
                        decision.BackoffMultiplier,
                        decision.EffectiveStaleSeconds,
                        decision.EffectiveRestartDelaySeconds,
                        decision.LongColdMode,
                        decision.LongColdSinceUtc,
                        decision.EffectiveRecoveryIntervalMinutes,
                        runtimeSettings.MetadataRefreshStaleSeconds,
                        runtimeSettings.MetadataRefreshRestartDelaySeconds,
                    }
                ),
            }, cancellationToken
        );
    }

    private async Task ResetMetadataResolutionAsync(TorrentSnapshot snapshot, TorrentManager manager,
        DateTimeOffset now, RuntimeSettingsSnapshot runtimeSettings, CancellationToken cancellationToken,
        TorrentMetadataRecoveryDecision decision)
    {
        var recreatedManager = await ResetAutomaticMetadataSessionCoreAsync(
            snapshot,
            manager,
            now,
            cancellationToken,
            decision
        );
        await RequestMetadataDiscoveryRefreshAsync(
            snapshot, recreatedManager, now, "automatic_stale_reset", cancellationToken,
            decision
        );

        await activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level             = ActivityLogLevel.Warning,
                Category          = "engine",
                EventType         = "torrent.metadata.reset_applied",
                Message           = "Recreated metadata discovery session after refresh and restart were not enough.",
                TorrentId         = snapshot.TorrentId,
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(
                    new
                    {
                        snapshot.State,
                        decision.ResolvingSinceUtc,
                        decision.LastDiscoveryActivityAtUtc,
                        decision.LastRefreshAtUtc,
                        decision.LastRestartAtUtc,
                        decision.LastResetAtUtc,
                        decision.StaleSinceUtc,
                        decision.RecoveryCycle,
                        decision.BackoffMultiplier,
                        decision.EffectiveStaleSeconds,
                        decision.EffectiveRestartDelaySeconds,
                        runtimeSettings.MetadataRefreshStaleSeconds,
                        runtimeSettings.MetadataRefreshRestartDelaySeconds,
                    }
                ),
            }, cancellationToken
        );
    }

    private async Task<TorrentManager> ResetMetadataSessionCoreAsync(TorrentSnapshot snapshot, TorrentManager manager,
        DateTimeOffset now, string origin, CancellationToken cancellationToken,
        TorrentMetadataRecoveryDecision? decision = null)
    {
        await RecordMetadataResetRequestedAsync(
            snapshot,
            manager,
            now,
            origin,
            cancellationToken,
            decision);

        await _gate.WaitAsync(cancellationToken);
        try
        {
            await EnsureManagerStoppedAsync(manager, cancellationToken);
            await MeasureMonoTorrentOperationAsync(
                "engine_remove_metadata_session",
                snapshot.TorrentId,
                snapshot.Name,
                async () => await _engine!.RemoveAsync(manager, RemoveMode.CacheDataOnly)
            );

            _managers.TryRemove(snapshot.TorrentId, out _);
            _torrentIdsByManager.TryRemove(manager, out _);
            ForgetObservedTorrent(snapshot.TorrentId);
            _observedUploadedSessionBytes.TryRemove(snapshot.TorrentId, out _);

            TorrentManager recreatedManager;
            try
            {
                var magnet = MagnetLink.Parse(snapshot.MagnetUri);
                var downloadRootPath =
                        MonoTorrentRecoveryPathResolver.ResolveDownloadRootPath(snapshot, servicePaths.DownloadRootPath);
                recreatedManager = await MeasureMonoTorrentOperationAsync(
                    "engine_recreate_metadata_session",
                    snapshot.TorrentId,
                    snapshot.Name,
                    async () => await _engine!.AddAsync(
                        magnet,
                        downloadRootPath,
                        CreateTorrentSettings(appliedEngineSettingsState.EngineAllowPeerExchange)
                    )
                );
            }
            catch (Exception exception) when (exception is not OperationCanceledException ||
                                              !cancellationToken.IsCancellationRequested)
            {
                // The old session is already gone from the engine; leave the torrent detached rather than retrying
                // inside an operator request.
                ForgetTorrentRuntimeState(snapshot.TorrentId, manager);
                throw new MetadataSessionDetachedException(exception);
            }

            RegisterManager(snapshot.TorrentId, recreatedManager);
            _managers[snapshot.TorrentId] = recreatedManager;
            return recreatedManager;
        }
        finally
        {
            _gate.Release();
        }
    }

    private async Task MarkMetadataResetDetachedAsync(TorrentSnapshot snapshot, Exception failure)
    {
        var now = DateTimeOffset.UtcNow;
        snapshot.State = ContractTorrentState.Error;
        snapshot.ErrorMessage = $"Metadata session reset could not re-add the torrent: {failure.Message}";
        snapshot.ConnectedPeerCount = 0;
        snapshot.DownloadRateBytesPerSecond = 0;
        snapshot.UploadRateBytesPerSecond = 0;
        snapshot.LastActivityAtUtc = now;
        await torrentStateStore.UpdateAsync(snapshot, CancellationToken.None);
        await torrentHistoryService.ObserveSnapshotAsync(snapshot, CancellationToken.None);
        await activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level = ActivityLogLevel.Error,
                Category = "engine",
                EventType = "torrent.metadata.reset_failed",
                Message = $"Metadata session reset could not re-add torrent '{snapshot.Name}'; it is in Error until removed or the service restarts.",
                TorrentId = snapshot.TorrentId,
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(new
                {
                    Error = failure.Message,
                    ExceptionType = failure.GetType().FullName,
                }),
            },
            CancellationToken.None);
    }

    private sealed class MetadataSessionDetachedException(Exception innerException)
        : Exception(innerException.Message, innerException);

    private async Task<TorrentManager> ResetAutomaticMetadataSessionCoreAsync(
        TorrentSnapshot snapshot,
        TorrentManager manager,
        DateTimeOffset now,
        CancellationToken cancellationToken,
        TorrentMetadataRecoveryDecision decision)
    {
        await RecordMetadataResetRequestedAsync(
            snapshot,
            manager,
            now,
            "automatic_stale_reset",
            cancellationToken,
            decision);

        var magnet = MagnetLink.Parse(snapshot.MagnetUri);
        var downloadRootPath =
                MonoTorrentRecoveryPathResolver.ResolveDownloadRootPath(snapshot, servicePaths.DownloadRootPath);

        await _gate.WaitAsync(cancellationToken);
        try
        {
            if (!_managers.TryGetValue(snapshot.TorrentId, out var registeredManager) ||
                !ReferenceEquals(registeredManager, manager))
            {
                throw new InvalidOperationException(
                    $"Torrent '{snapshot.TorrentId}' changed managers before its automatic metadata reset began.");
            }

            _managers.TryRemove(snapshot.TorrentId, out _);
            _torrentIdsByManager.TryRemove(manager, out _);
            ForgetObservedTorrent(snapshot.TorrentId);
            _observedUploadedSessionBytes.TryRemove(snapshot.TorrentId, out _);
        }
        finally
        {
            _gate.Release();
        }

        var removedFromEngine = false;
        try
        {
            await EnsureManagerStoppedAsync(manager, cancellationToken, snapshot.TorrentId);
            cancellationToken.ThrowIfCancellationRequested();

            try
            {
                await MeasureMonoTorrentOperationAsync(
                    "engine_remove_metadata_session",
                    snapshot.TorrentId,
                    snapshot.Name,
                    async () => await _engine!.RemoveAsync(manager, RemoveMode.CacheDataOnly));
                removedFromEngine = true;
            }
            catch (Exception exception) when (!cancellationToken.IsCancellationRequested)
            {
                if (_engine!.Contains(manager))
                {
                    throw;
                }

                removedFromEngine = true;
                await activityLogService.TryWriteActivityLogAsync(
                    new ActivityLogWriteRequest
                    {
                        Level = ActivityLogLevel.Warning,
                        Category = "runtime",
                        EventType = "runtime.metadata.reset_remove_cleanup_failed",
                        Message = $"Metadata reset removed torrent '{snapshot.Name}' but cache cleanup failed; recreation will continue.",
                        TorrentId = snapshot.TorrentId,
                        ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                        DetailsJson = JsonSerializer.Serialize(
                            new
                            {
                                snapshot.TorrentId,
                                TorrentName = snapshot.Name,
                                Error = exception.Message,
                            })
                    },
                    CancellationToken.None);
            }

            var recreatedManager = await RecreateAutomaticMetadataManagerWithRetryAsync(
                snapshot,
                magnet,
                downloadRootPath,
                cancellationToken);

            await _gate.WaitAsync(cancellationToken);
            try
            {
                RegisterManager(snapshot.TorrentId, recreatedManager);
                _managers[snapshot.TorrentId] = recreatedManager;
            }
            finally
            {
                _gate.Release();
            }

            return recreatedManager;
        }
        catch
        {
            if (!removedFromEngine && !cancellationToken.IsCancellationRequested)
            {
                await _gate.WaitAsync(CancellationToken.None);
                try
                {
                    _torrentIdsByManager[manager] = snapshot.TorrentId;
                    _managers[snapshot.TorrentId] = manager;
                }
                finally
                {
                    _gate.Release();
                }
            }

            throw;
        }
    }

    private async Task<TorrentManager> RecreateAutomaticMetadataManagerWithRetryAsync(
        TorrentSnapshot snapshot,
        MagnetLink magnet,
        string downloadRootPath,
        CancellationToken cancellationToken)
    {
        while (true)
        {
            cancellationToken.ThrowIfCancellationRequested();
            try
            {
                return await MeasureMonoTorrentOperationAsync(
                    "engine_recreate_metadata_session",
                    snapshot.TorrentId,
                    snapshot.Name,
                    async () => await _engine!.AddAsync(
                        magnet,
                        downloadRootPath,
                        CreateTorrentSettings(appliedEngineSettingsState.EngineAllowPeerExchange)));
            }
            catch (Exception exception) when (!cancellationToken.IsCancellationRequested)
            {
                await activityLogService.TryWriteActivityLogAsync(
                    new ActivityLogWriteRequest
                    {
                        Level = ActivityLogLevel.Warning,
                        Category = "runtime",
                        EventType = "runtime.metadata.reset_recreate_retry",
                        Message = $"Metadata reset could not recreate torrent '{snapshot.Name}'; retrying after cooldown.",
                        TorrentId = snapshot.TorrentId,
                        ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                        DetailsJson = JsonSerializer.Serialize(
                            new
                            {
                                snapshot.TorrentId,
                                TorrentName = snapshot.Name,
                                Error = exception.Message,
                                RetryDelaySeconds = MetadataResetRecreateRetryDelay.TotalSeconds,
                            })
                    },
                    CancellationToken.None);
                await Task.Delay(MetadataResetRecreateRetryDelay, cancellationToken);
            }
        }
    }

    private async Task RecordMetadataResetRequestedAsync(
        TorrentSnapshot snapshot,
        TorrentManager manager,
        DateTimeOffset now,
        string origin,
        CancellationToken cancellationToken,
        TorrentMetadataRecoveryDecision? decision = null)
    {
        var recoveryState = _metadataRecoveryStates.GetOrAdd(
            snapshot.TorrentId, _ => new TorrentMetadataRecoveryState()
        );
        recoveryState.MarkReset(now);

        await activityLogService.TryWriteActivityLogAsync(
            new ActivityLogWriteRequest
            {
                Level             = ActivityLogLevel.Warning,
                Category          = "engine",
                EventType         = "torrent.metadata.reset_requested",
                Message           = $"Recreating metadata discovery session ({origin}).",
                TorrentId         = snapshot.TorrentId,
                ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                DetailsJson = JsonSerializer.Serialize(
                    new
                    {
                        Origin = origin,
                        snapshot.State,
                        manager.OpenConnections,
                        TrackerCount = CountTrackers(manager),
                        decision = decision is null ? null : new
                        {
                            decision.Value.ResolvingSinceUtc,
                            decision.Value.LastDiscoveryActivityAtUtc,
                            decision.Value.LastRefreshAtUtc,
                            decision.Value.LastRestartAtUtc,
                            decision.Value.LastResetAtUtc,
                            decision.Value.StaleSinceUtc,
                            decision.Value.RecoveryCycle,
                            decision.Value.BackoffMultiplier,
                            decision.Value.EffectiveStaleSeconds,
                            decision.Value.EffectiveRestartDelaySeconds,
                        },
                    }
                ),
            }, cancellationToken
        );
    }

    private void NoteMetadataDiscoveryActivity(Guid torrentId, DateTimeOffset now)
    {
        _metadataRecoveryStates.GetOrAdd(torrentId, _ => new TorrentMetadataRecoveryState())
                               .NoteDiscoveryActivity(now);
    }

    internal static TorrentSettings CreateTorrentSettings(bool allowPeerExchange)
    {
        return new TorrentSettingsBuilder
        {
            AllowPeerExchange = allowPeerExchange,
        }.ToSettings();
    }

    private void ResetMetadataRecoveryState(Guid torrentId)
    {
        if (_metadataRecoveryStates.TryGetValue(torrentId, out var state))
        {
            state.Reset();
        }
    }

    private void ResetDownloadRecoveryState(Guid torrentId)
    {
        if (_downloadRecoveryStates.TryGetValue(torrentId, out var state))
        {
            state.Reset();
        }
    }

    private Task HandleConnectionAttemptFailedAsync(Guid torrentId, ConnectionAttemptFailedEventArgs eventArgs)
    {
        _connectionActivitySummaries.RegisterConnectionFailure(
            torrentId,
            DateTimeOffset.UtcNow,
            eventArgs.Reason.ToString()
        );
        return Task.CompletedTask;
    }

    private async Task WriteConnectionActivitySummariesAsync(
        DateTimeOffset now,
        IReadOnlyList<KeyValuePair<Guid, TorrentManager>> managers,
        CancellationToken cancellationToken)
    {
        foreach (var summary in _connectionActivitySummaries.DrainReady(now, ConnectionActivitySummaryInterval))
        {
            var manager = managers.FirstOrDefault(entry => entry.Key == summary.TorrentId).Value;
            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level = ActivityLogLevel.Information,
                    Category = "runtime",
                    EventType = "runtime.connection.activity_summary",
                    Message = $"Connection activity summary for torrent '{manager?.Name ?? summary.TorrentId.ToString()}'.",
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(
                        new
                        {
                            summary.TorrentId,
                            TorrentName = manager?.Name,
                            summary.WindowStartedAtUtc,
                            summary.WindowEndedAtUtc,
                            WindowSeconds = (summary.WindowEndedAtUtc - summary.WindowStartedAtUtc).TotalSeconds,
                            summary.PeersFoundEvents,
                            summary.NewPeersFound,
                            summary.PeerConnectedEvents,
                            summary.PeerDisconnectedEvents,
                            summary.ConnectionFailureEvents,
                            summary.ConnectionFailuresByReason,
                        }
                    ),
                },
                cancellationToken
            );
        }
    }

    private static long CalculateDownloadedBytes(long? totalBytes, double progressPercent, long existingDownloadedBytes)
    {
        if (totalBytes is null)
        {
            return existingDownloadedBytes;
        }

        var boundedProgress = Math.Clamp(progressPercent, 0, 100);
        var observedDownloadedBytes =
            (long) Math.Round(totalBytes.Value * (boundedProgress / 100d), MidpointRounding.AwayFromZero);
        return Math.Max(existingDownloadedBytes, observedDownloadedBytes);
    }

    private static TorrentDownloadActivityState ResolveDownloadActivityState(
        TorrentSnapshot existing,
        TorrentManager manager,
        long? totalBytes,
        long downloadedBytes,
        bool preserveActiveDownloadAttemptWhenStopped)
    {
        var incomplete = totalBytes is null || downloadedBytes < totalBytes.Value;
        if (existing.DesiredState == TorrentDesiredState.Runnable && !existing.IsQueueHeld &&
            manager.HasMetadata && !manager.Complete && incomplete)
        {
            if (IsManagerRunning(manager))
            {
                return TorrentDownloadActivityState.Active;
            }

            if ((preserveActiveDownloadAttemptWhenStopped &&
                 existing.State == ContractTorrentState.Downloading) ||
                (existing.DownloadNoProgressStartedAtUtc is not null && !existing.IsDownloadYielded))
            {
                return TorrentDownloadActivityState.Suspended;
            }

            return TorrentDownloadActivityState.Queued;
        }

        return TorrentDownloadActivityState.Inactive;
    }

    private static long CalculateRecoveredCompletedDownloadedBytes(TorrentSnapshot snapshot)
    {
        return snapshot.TotalBytes is > 0 ? Math.Max(snapshot.DownloadedBytes, snapshot.TotalBytes.Value) :
                snapshot.DownloadedBytes;
    }

    private long CalculateUploadedBytes(Guid torrentId, long existingUploadedBytes, long currentSessionUploadedBytes)
    {
        if (!_observedUploadedSessionBytes.TryGetValue(torrentId, out var previousSessionUploadedBytes))
        {
            _observedUploadedSessionBytes[torrentId] = currentSessionUploadedBytes;
            return existingUploadedBytes + Math.Max(0L, currentSessionUploadedBytes);
        }

        _observedUploadedSessionBytes[torrentId] = currentSessionUploadedBytes;
        var delta = currentSessionUploadedBytes >= previousSessionUploadedBytes ?
                currentSessionUploadedBytes - previousSessionUploadedBytes : currentSessionUploadedBytes;
        return existingUploadedBytes + Math.Max(0L, delta);
    }

    internal static DateTimeOffset? ResolveCompletedAtUtc(
        DateTimeOffset? existingCompletedAtUtc,
        ContractTorrentState state,
        DateTimeOffset now)
    {
        return state is ContractTorrentState.Completed or ContractTorrentState.Seeding
            ? existingCompletedAtUtc ?? now
            : null;
    }

    private static DateTimeOffset? ResolveSeedingStartedAtUtc(DateTimeOffset? existingSeedingStartedAtUtc,
        ContractTorrentState                                                  state, DateTimeOffset now)
    {
        return state == ContractTorrentState.Seeding ? existingSeedingStartedAtUtc ?? now : existingSeedingStartedAtUtc;
    }

    private async Task<SeedingPolicyDecision> ShouldStopSeedingAsync(TorrentSnapshot snapshot, DateTimeOffset now,
        CancellationToken                                                            cancellationToken)
    {
        var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);

        return SeedingPolicyEvaluator.Evaluate(
            runtimeSettings.SeedingStopMode, runtimeSettings.SeedingStopRatio, runtimeSettings.SeedingStopMinutes,
            snapshot.UploadedBytes, snapshot.TotalBytes, snapshot.SeedingStartedAtUtc, now
        );
    }

    private async Task<SeedingPolicyApplicationResult> ApplySeedingPolicyIfNeededAsync(
        TorrentSnapshot snapshot,
        TorrentManager manager,
        DateTimeOffset now,
        CancellationToken cancellationToken,
        TorrentCompletionFinalizationCheckResult? finalizationResult)
    {
        var runtimeSettings = await runtimeSettingsService.GetEffectiveSettingsAsync(cancellationToken);
        var seedingDecision = SeedingPolicyEvaluator.Evaluate(
            runtimeSettings.SeedingStopMode, runtimeSettings.SeedingStopRatio, runtimeSettings.SeedingStopMinutes,
            snapshot.UploadedBytes, snapshot.TotalBytes, snapshot.SeedingStartedAtUtc, now
        );
        if (!seedingDecision.ShouldStop)
        {
            return new SeedingPolicyApplicationResult(snapshot, EngineStopReady: true);
        }

        var engineStopReady = IsManagerStoppedForCompletion(manager);
        if (finalizationResult?.IsReady != true)
        {
            return new SeedingPolicyApplicationResult(snapshot, engineStopReady);
        }

        if (!engineStopReady)
        {
            engineStopReady = managerStopCoordinator.TryTakeCompletedOrSchedule(
                snapshot.TorrentId,
                snapshot.Name,
                async backgroundCancellationToken =>
                    await EnsureManagerStoppedAsync(manager, backgroundCancellationToken),
                _backgroundOperationCts.Token,
                out _
            );
        }

        var completedSnapshot = new TorrentSnapshot
        {
            TorrentId                         = snapshot.TorrentId,
            Name                              = snapshot.Name,
            CategoryKey                       = snapshot.CategoryKey,
            CompletionCallbackLabel           = snapshot.CompletionCallbackLabel,
            InvokeCompletionCallback          = snapshot.InvokeCompletionCallback,
            CompletionCallbackState           = snapshot.CompletionCallbackState,
            CompletionCallbackPendingSinceUtc = snapshot.CompletionCallbackPendingSinceUtc,
            CompletionCallbackInvokedAtUtc    = snapshot.CompletionCallbackInvokedAtUtc,
            CompletionCallbackLastError       = snapshot.CompletionCallbackLastError,
            CompletionCallbackFeedbackReceivedAtUtc = snapshot.CompletionCallbackFeedbackReceivedAtUtc,
            CompletionCallbackFeedbackJson = snapshot.CompletionCallbackFeedbackJson,
            State                             = ContractTorrentState.Completed,
            DesiredState                      = snapshot.DesiredState,
            MagnetUri                         = snapshot.MagnetUri,
            InfoHash                          = snapshot.InfoHash,
            DownloadRootPath                  = snapshot.DownloadRootPath,
            SavePath                          = snapshot.SavePath,
            ProgressPercent                   = snapshot.ProgressPercent,
            DownloadedBytes                   = snapshot.DownloadedBytes,
            UploadedBytes                     = snapshot.UploadedBytes,
            TotalBytes                        = snapshot.TotalBytes,
            ConnectedPeerCount                = 0,
            DownloadRateBytesPerSecond        = 0,
            UploadRateBytesPerSecond          = 0,
            TrackerCount                      = snapshot.TrackerCount,
            AddedAtUtc                        = snapshot.AddedAtUtc,
            OrdinaryQueueOrder                = snapshot.OrdinaryQueueOrder,
            PriorityQueueOrder                = snapshot.PriorityQueueOrder,
            IsQueueHeld                       = snapshot.IsQueueHeld,
            CompletedAtUtc                    = snapshot.CompletedAtUtc,
            SeedingStartedAtUtc               = snapshot.SeedingStartedAtUtc,
            SeedingPolicyAppliedAtUtc         = snapshot.SeedingPolicyAppliedAtUtc ?? now,
            DownloadNoProgressStartedAtUtc    = snapshot.DownloadNoProgressStartedAtUtc,
            DownloadLastYieldedAtUtc           = snapshot.DownloadLastYieldedAtUtc,
            IsDownloadYielded                  = snapshot.IsDownloadYielded,
            LastActivityAtUtc                 = now,
            ErrorMessage                      = snapshot.ErrorMessage,
        };

        if (snapshot.SeedingPolicyAppliedAtUtc is null)
        {
            await SaveSnapshotAsync(completedSnapshot, cancellationToken);
            await activityLogService.TryWriteActivityLogAsync(
                new ActivityLogWriteRequest
                {
                    Level     = ActivityLogLevel.Information,
                    Category  = "torrent",
                    EventType = "torrent.seeding.stopped_policy",
                    Message =
                            $"Applied the '{seedingDecision.Reason}' seeding stop policy to torrent '{snapshot.Name}'.",
                    TorrentId         = snapshot.TorrentId,
                    ServiceInstanceId = serviceInstanceContext.ServiceInstanceId,
                    DetailsJson = JsonSerializer.Serialize(
                        new
                        {
                            seedingDecision.Reason,
                            seedingDecision.CurrentRatio,
                            seedingDecision.CurrentSeedingMinutes, runtimeSettings.SeedingStopMode,
                            runtimeSettings.SeedingStopRatio, runtimeSettings.SeedingStopMinutes,
                            EngineStopReady = engineStopReady,
                            completedSnapshot.SeedingPolicyAppliedAtUtc,
                        }
                    ),
                }, cancellationToken
            );
        }

        return new SeedingPolicyApplicationResult(completedSnapshot, engineStopReady);
    }

    private static TorrentSnapshot ApplyFileCompletionVisibilityIfNeeded(
        TorrentSnapshot snapshot,
        TorrentManager manager,
        TorrentCompletionFinalizationCheckResult? finalizationResult)
    {
        if (snapshot.State is ContractTorrentState.Completed or ContractTorrentState.Paused or ContractTorrentState.Error or
            ContractTorrentState.Removed or ContractTorrentState.ResolvingMetadata)
        {
            return snapshot;
        }

        if (!manager.HasMetadata)
        {
            return snapshot;
        }

        var looksDownloadComplete = manager.Complete ||
                                    snapshot.ProgressPercent >= 100d ||
                                    snapshot.TotalBytes is > 0 && snapshot.DownloadedBytes >= snapshot.TotalBytes.Value;
        if (!looksDownloadComplete)
        {
            return snapshot;
        }

        if (finalizationResult?.IsReady == true)
        {
            return snapshot;
        }

        snapshot.State = ContractTorrentState.WaitingForFileCompletion;
        snapshot.CompletedAtUtc = null;
        snapshot.SeedingStartedAtUtc = null;
        snapshot.ConnectedPeerCount = 0;
        snapshot.DownloadRateBytesPerSecond = 0;
        snapshot.UploadRateBytesPerSecond = 0;
        return snapshot;
    }

    private static ContractTorrentState MapState(TorrentManager manager, ContractTorrentState existingState,
        TorrentDesiredState                                     desiredState)
    {
        if (desiredState == TorrentDesiredState.Paused && manager.State is not MonoTorrent.Client.TorrentState.Error)
        {
            return ContractTorrentState.Paused;
        }

        return manager.State switch
        {
            MonoTorrent.Client.TorrentState.Metadata => ContractTorrentState.ResolvingMetadata,
            MonoTorrent.Client.TorrentState.Downloading => ContractTorrentState.Downloading,
            MonoTorrent.Client.TorrentState.Seeding => ContractTorrentState.Seeding,
            MonoTorrent.Client.TorrentState.Error => ContractTorrentState.Error,
            MonoTorrent.Client.TorrentState.Paused =>
                    desiredState == TorrentDesiredState.Paused ? ContractTorrentState.Paused :
                            ContractTorrentState.Queued,
            MonoTorrent.Client.TorrentState.Hashing or MonoTorrent.Client.TorrentState.HashingPaused or
                    MonoTorrent.Client.TorrentState.FetchingHashes => ContractTorrentState.Queued,
            MonoTorrent.Client.TorrentState.Starting => ContractTorrentState.Queued,
            MonoTorrent.Client.TorrentState.Stopping => desiredState == TorrentDesiredState.Paused ?
                    ContractTorrentState.Paused : existingState      == ContractTorrentState.Completed ?
                            ContractTorrentState.Completed : ContractTorrentState.Queued,
            MonoTorrent.Client.TorrentState.Stopped => existingState switch
            {
                ContractTorrentState.Completed => ContractTorrentState.Completed,
                _ when manager.Complete => ContractTorrentState.Queued,
                _ => ContractTorrentState.Queued,
            },
            _ => existingState,
        };
    }

    private static bool ShouldStartOnRecovery(TorrentSnapshot snapshot)
    {
        return snapshot.DesiredState == TorrentDesiredState.Runnable &&
                !HasPersistedCompletion(snapshot) &&
                snapshot.State is not ContractTorrentState.Completed and not ContractTorrentState.Error and
                        not ContractTorrentState.Removed;
    }

    private static bool ShouldPreservePersistedCompletion(TorrentSnapshot snapshot, TorrentManager manager)
    {
        return HasPersistedCompletion(snapshot) && !manager.Complete;
    }

    private static bool HasPersistedCompletion(TorrentSnapshot snapshot)
    {
        return snapshot.State is ContractTorrentState.Completed or ContractTorrentState.Seeding ||
               snapshot.CompletedAtUtc is not null;
    }

    internal static TorrentSnapshot NormalizeCompletedErrorSnapshot(TorrentSnapshot snapshot, bool finalPayloadVisible,
        DateTimeOffset now)
    {
        if (snapshot.State != ContractTorrentState.Error || !finalPayloadVisible || !LooksTransferComplete(snapshot))
        {
            return snapshot;
        }

        snapshot.State                      = ContractTorrentState.Completed;
        snapshot.ProgressPercent            = Math.Max(100d, snapshot.ProgressPercent);
        snapshot.CompletedAtUtc           ??= snapshot.SeedingStartedAtUtc ?? now;
        snapshot.ConnectedPeerCount         = 0;
        snapshot.DownloadRateBytesPerSecond = 0;
        snapshot.UploadRateBytesPerSecond   = 0;
        snapshot.ErrorMessage               = null;
        return snapshot;
    }

    private static TorrentSnapshot NormalizeCompletedErrorIfPayloadVisible(
        TorrentSnapshot snapshot,
        TorrentCompletionFinalizationCheckResult? finalizationResult,
        DateTimeOffset now)
    {
        if (snapshot.State != ContractTorrentState.Error)
        {
            return snapshot;
        }

        return NormalizeCompletedErrorSnapshot(snapshot, finalizationResult?.IsReady == true, now);
    }

    private static bool LooksTransferComplete(TorrentSnapshot snapshot)
    {
        return snapshot.CompletedAtUtc is not null ||
               snapshot.SeedingStartedAtUtc is not null ||
               snapshot.ProgressPercent >= 100d ||
               snapshot.TotalBytes is > 0 && snapshot.DownloadedBytes >= snapshot.TotalBytes.Value;
    }

    private static int CountTrackers(TorrentManager manager)
    {
        return manager.TrackerManager?.Tiers.Sum(tier => tier.Trackers.Count) ??
                manager.MagnetLink?.AnnounceUrls?.Count ?? 0;
    }

    private static bool CanPause(ContractTorrentState state)
    {
        return state is ContractTorrentState.Downloading or ContractTorrentState.Seeding or
                ContractTorrentState.Queued or ContractTorrentState.ResolvingMetadata or
                ContractTorrentState.WaitingForFileCompletion;
    }

    private static bool CanResume(ContractTorrentState state)
    {
        return state is ContractTorrentState.Paused or ContractTorrentState.Error;
    }

    private static bool IsManagerRunning(TorrentManager manager)
    {
        return manager.State is not MonoTorrent.Client.TorrentState.Stopped and
                not MonoTorrent.Client.TorrentState.Paused and not MonoTorrent.Client.TorrentState.Error;
    }

    private static bool IsManagerStoppedForCompletion(TorrentManager manager)
    {
        return manager.State is MonoTorrent.Client.TorrentState.Stopped or MonoTorrent.Client.TorrentState.Paused;
    }

    private async Task EnsureManagerStoppedAsync(
        TorrentManager manager,
        CancellationToken cancellationToken,
        Guid? torrentId = null)
    {
        if (manager.State is MonoTorrent.Client.TorrentState.Stopped or MonoTorrent.Client.TorrentState.Stopping)
        {
            return;
        }

        cancellationToken.ThrowIfCancellationRequested();
        await MeasureMonoTorrentOperationAsync(
            "manager_stop",
            torrentId ?? GetTorrentId(manager),
            manager.Name,
            async () => await manager.StopAsync(TimeSpan.FromSeconds(2))
        );
    }

    private async Task EnsureManagerPausedAsync(TorrentManager manager, CancellationToken cancellationToken)
    {
        await WaitForManagerToBecomeRestartableAsync(manager, cancellationToken);

        if (manager.State is MonoTorrent.Client.TorrentState.Paused or MonoTorrent.Client.TorrentState.Stopped)
        {
            return;
        }

        cancellationToken.ThrowIfCancellationRequested();
        await MeasureMonoTorrentOperationAsync(
            "manager_pause",
            GetTorrentId(manager),
            manager.Name,
            async () => await manager.PauseAsync()
        );
    }

    private async Task EnsureManagerStartedAsync(TorrentManager manager, CancellationToken cancellationToken)
    {
        if (payloadRejections?.IsBlocked(GetTorrentId(manager) ?? Guid.Empty) == true) { return; }
        await WaitForManagerToBecomeRestartableAsync(manager, cancellationToken);

        if (!IsManagerRunning(manager))
        {
            await MeasureMonoTorrentOperationAsync(
                "manager_start",
                GetTorrentId(manager),
                manager.Name,
                async () => await manager.StartAsync()
            );
        }
    }

    private static async Task WaitForManagerToBecomeRestartableAsync(TorrentManager manager,
        CancellationToken                                                           cancellationToken)
    {
        if (manager.State != MonoTorrent.Client.TorrentState.Stopping)
        {
            return;
        }

        var startedAt = DateTimeOffset.UtcNow;
        while (manager.State == MonoTorrent.Client.TorrentState.Stopping)
        {
            cancellationToken.ThrowIfCancellationRequested();

            if (DateTimeOffset.UtcNow - startedAt > TimeSpan.FromSeconds(2))
            {
                throw new ServiceOperationException(
                    "torrent_resume_pending_stop",
                    "Torrent is still stopping. Try the resume request again in a moment.",
                    StatusCodes.Status409Conflict, nameof(manager)
                );
            }

            await Task.Delay(50, cancellationToken);
        }
    }

    private static TorrentSnapshot CreatePausedSnapshot(TorrentSnapshot snapshot, DateTimeOffset now)
    {
        snapshot.DesiredState               = TorrentDesiredState.Paused;
        snapshot.State                      = ContractTorrentState.Paused;
        snapshot.ConnectedPeerCount         = 0;
        snapshot.DownloadRateBytesPerSecond = 0;
        snapshot.UploadRateBytesPerSecond   = 0;
        snapshot.LastActivityAtUtc          = now;
        return snapshot;
    }

    private async Task<TorrentSnapshot> PreserveLatestPersistedCallbackProgressAsync(TorrentSnapshot candidate,
        CancellationToken cancellationToken)
    {
        var latest = await torrentStateStore.GetAsync(candidate.TorrentId, cancellationToken);
        if (latest is null || !ShouldPreserveLatestPersistedCallbackProgress(candidate, latest))
        {
            return candidate;
        }

        candidate.CompletionCallbackState = latest.CompletionCallbackState;
        candidate.CompletionCallbackPendingSinceUtc = latest.CompletionCallbackPendingSinceUtc;
        candidate.CompletionCallbackInvokedAtUtc = latest.CompletionCallbackInvokedAtUtc;
        candidate.CompletionCallbackLastError = latest.CompletionCallbackLastError;
        candidate.CompletionCallbackFeedbackReceivedAtUtc = latest.CompletionCallbackFeedbackReceivedAtUtc;
        candidate.CompletionCallbackFeedbackJson = latest.CompletionCallbackFeedbackJson;
        return candidate;
    }

    private static bool ShouldPreserveLatestPersistedCallbackProgress(TorrentSnapshot candidate, TorrentSnapshot latest)
    {
        if (!string.IsNullOrWhiteSpace(latest.CompletionCallbackFeedbackJson) &&
            string.IsNullOrWhiteSpace(candidate.CompletionCallbackFeedbackJson))
        {
            return true;
        }

        return GetCallbackProgressRank(latest.CompletionCallbackState) >
               GetCallbackProgressRank(candidate.CompletionCallbackState);
    }

    private static int GetCallbackProgressRank(TorrentCompletionCallbackState? state)
    {
        return state switch
        {
            null => 0,
            TorrentCompletionCallbackState.PendingFinalization => 1,
            TorrentCompletionCallbackState.WaitingForFeedback => 2,
            TorrentCompletionCallbackState.Invoked => 3,
            TorrentCompletionCallbackState.Failed => 3,
            TorrentCompletionCallbackState.TimedOut => 3,
            _ => 0,
        };
    }

    private static TorrentSummaryDto MapSummary(TorrentSnapshot snapshot, TorrentQueueDiagnostic diagnostic)
    {
        var queueCapabilities = TorrentQueuePolicy.GetCapabilities(snapshot);
        return new TorrentSummaryDto
        {
            TorrentId                         = snapshot.TorrentId,
            Name                              = snapshot.Name,
            CategoryKey                       = snapshot.CategoryKey,
            State                             = snapshot.State,
            ProgressPercent                   = snapshot.ProgressPercent,
            DownloadedBytes                   = snapshot.DownloadedBytes,
            TotalBytes                        = snapshot.TotalBytes,
            DownloadRateBytesPerSecond        = snapshot.DownloadRateBytesPerSecond,
            UploadRateBytesPerSecond          = snapshot.UploadRateBytesPerSecond,
            TrackerCount                      = snapshot.TrackerCount,
            ConnectedPeerCount                = snapshot.ConnectedPeerCount,
            WaitReason                        = diagnostic.WaitReason,
            QueuePosition                     = diagnostic.QueuePosition,
            PriorityQueuePosition             = diagnostic.PriorityQueuePosition,
            HeldQueuePosition                 = diagnostic.HeldQueuePosition,
            IsQueueHeld                       = diagnostic.IsQueueHeld,
            DownloadNoProgressStartedAtUtc    = snapshot.DownloadNoProgressStartedAtUtc,
            DownloadLastYieldedAtUtc          = snapshot.DownloadLastYieldedAtUtc,
            IsDownloadYielded                 = snapshot.IsDownloadYielded,
            AddedAtUtc                        = snapshot.AddedAtUtc,
            CompletedAtUtc                    = snapshot.CompletedAtUtc,
            LastActivityAtUtc                 = snapshot.LastActivityAtUtc,
            CompletionCallbackState           = snapshot.CompletionCallbackState?.ToString(),
            CompletionCallbackPendingSinceUtc = snapshot.CompletionCallbackPendingSinceUtc,
            CompletionCallbackInvokedAtUtc    = snapshot.CompletionCallbackInvokedAtUtc,
            CompletionCallbackLastError       = snapshot.CompletionCallbackLastError,
            ErrorMessage                      = snapshot.ErrorMessage,
            CanRefreshMetadata                = CanRefreshMetadata(snapshot.State),
            CanRetryCompletionCallback        = CanRetryCompletionCallback(snapshot.CompletionCallbackState),
            CanPause                          = CanPause(snapshot.State),
            CanResume                         = CanResume(snapshot.State),
            CanMakeNext                       = queueCapabilities.CanMakeNext,
            CanHold                           = queueCapabilities.CanHold,
            CanReleaseHold                    = queueCapabilities.CanReleaseHold,
            CanResumeNext                     = queueCapabilities.CanResumeNext,
            CanResumeOnHold                   = queueCapabilities.CanResumeOnHold,
            CanRemove                         = snapshot.State is not ContractTorrentState.Removed,
        };
    }

    private TorrentDetailDto MapDetail(TorrentSnapshot snapshot, TorrentQueueDiagnostic diagnostic,
        RuntimeSettingsSnapshot?                       runtimeSettings, TorrentManager? manager = null)
    {
        var queueCapabilities = TorrentQueuePolicy.GetCapabilities(snapshot);
        var callbackFinalPayloadPath = Path.Combine(
            snapshot.DownloadRootPath ?? servicePaths.DownloadRootPath, snapshot.Name
        );
        string? callbackPendingReason = null;
        if (runtimeSettings is not null &&
            (snapshot.State == ContractTorrentState.WaitingForFileCompletion ||
             TorrentCompletionCallbackDiagnostics.ShouldSurfaceFinalizationStatus(
                 snapshot.CompletionCallbackState,
                 snapshot.CompletionCallbackLastError
             )))
        {
            var finalizationResult = CreateFinalizationCheckResult(snapshot, runtimeSettings, manager);
            callbackFinalPayloadPath = finalizationResult.FinalPayloadPath;
            callbackPendingReason    = finalizationResult.IsReady ? null : finalizationResult.PendingReason;
        }

        return new TorrentDetailDto
        {
            TorrentId                          = snapshot.TorrentId,
            Name                               = snapshot.Name,
            CategoryKey                        = snapshot.CategoryKey,
            State                              = snapshot.State,
            MagnetUri                          = snapshot.MagnetUri,
            InfoHash                           = snapshot.InfoHash,
            SavePath                           = snapshot.SavePath,
            ProgressPercent                    = snapshot.ProgressPercent,
            DownloadedBytes                    = snapshot.DownloadedBytes,
            TotalBytes                         = snapshot.TotalBytes,
            DownloadRateBytesPerSecond         = snapshot.DownloadRateBytesPerSecond,
            UploadRateBytesPerSecond           = snapshot.UploadRateBytesPerSecond,
            TrackerCount                       = snapshot.TrackerCount,
            ConnectedPeerCount                 = snapshot.ConnectedPeerCount,
            WaitReason                         = diagnostic.WaitReason,
            QueuePosition                      = diagnostic.QueuePosition,
            PriorityQueuePosition              = diagnostic.PriorityQueuePosition,
            HeldQueuePosition                  = diagnostic.HeldQueuePosition,
            IsQueueHeld                        = diagnostic.IsQueueHeld,
            DownloadNoProgressStartedAtUtc     = snapshot.DownloadNoProgressStartedAtUtc,
            DownloadLastYieldedAtUtc           = snapshot.DownloadLastYieldedAtUtc,
            IsDownloadYielded                  = snapshot.IsDownloadYielded,
            AddedAtUtc                         = snapshot.AddedAtUtc,
            CompletedAtUtc                     = snapshot.CompletedAtUtc,
            LastActivityAtUtc                  = snapshot.LastActivityAtUtc,
            CompletionCallbackState            = snapshot.CompletionCallbackState?.ToString(),
            CompletionCallbackPendingSinceUtc  = snapshot.CompletionCallbackPendingSinceUtc,
            CompletionCallbackInvokedAtUtc     = snapshot.CompletionCallbackInvokedAtUtc,
            CompletionCallbackFinalPayloadPath = callbackFinalPayloadPath,
            CompletionCallbackPendingReason    = callbackPendingReason,
            CompletionCallbackLastError        = snapshot.CompletionCallbackLastError,
            CompletionCallbackFeedback         = CompletionCallbackFeedbackMapper.Deserialize(snapshot.CompletionCallbackFeedbackJson),
            ErrorMessage                       = snapshot.ErrorMessage,
            CanRefreshMetadata                 = CanRefreshMetadata(snapshot.State),
            CanRetryCompletionCallback         = CanRetryCompletionCallback(snapshot.CompletionCallbackState),
            CanPause                           = CanPause(snapshot.State),
            CanResume                          = CanResume(snapshot.State),
            CanMakeNext                        = queueCapabilities.CanMakeNext,
            CanHold                           = queueCapabilities.CanHold,
            CanReleaseHold                    = queueCapabilities.CanReleaseHold,
            CanResumeNext                     = queueCapabilities.CanResumeNext,
            CanResumeOnHold                   = queueCapabilities.CanResumeOnHold,
            CanRemove                          = snapshot.State is not ContractTorrentState.Removed,
        };
    }

    private static bool CanRefreshMetadata(ContractTorrentState state)
    {
        return state == ContractTorrentState.ResolvingMetadata;
    }

    private static bool CanRetryCompletionCallback(TorrentCompletionCallbackState? callbackState)
    {
        return callbackState is TorrentCompletionCallbackState.Failed or TorrentCompletionCallbackState.TimedOut;
    }

    private TorrentCompletionFinalizationCheckResult CreateFinalizationCheckResult(TorrentSnapshot snapshot,
        RuntimeSettingsSnapshot runtimeSettings, TorrentManager? manager)
    {
        return CreateFinalizationCheckResult(snapshot, runtimeSettings, GetObservedFilePaths(manager));
    }

    private TorrentCompletionFinalizationCheckResult CreateFinalizationCheckResult(TorrentSnapshot snapshot,
        RuntimeSettingsSnapshot runtimeSettings, IReadOnlyList<TorrentCompletionObservedFilePaths>? observedFiles)
    {
        return finalizationChecker.Check(snapshot, runtimeSettings, observedFiles);
    }

    private async Task<bool> RejectInvalidMediaPayloadAsync(TorrentSnapshot snapshot, TorrentManager manager, CancellationToken token)
    {
        if (payloadRejections is null || !manager.HasMetadata || !TorrentPayloadRejectionCoordinator.IsMediaCategory(snapshot.CategoryKey)) { return false; }
        var metadataFiles = manager.Files.Select(file => file.Path).ToArray();
        var policy = appliedEngineSettingsState.MediaPayloadPolicy
            ?? throw new InvalidOperationException("Startup payload validation settings have not been initialized.");
        var inspection = policy.Inspect(metadataFiles);
        if (!inspection.Rejected && !inspection.IsPending) { return false; }
        const string heldMessage = "Invalid media payload blocked pending rejection cleanup.";
        var held = await payloadRejections.InspectAsync(snapshot, inspection,
            GetCleanupCandidatePaths(manager).Append(snapshot.SavePath).Distinct(StringComparer.Ordinal).ToArray(),
            async () =>
            {
                await EnsureManagerStoppedAsync(manager, token, snapshot.TorrentId);
                if (snapshot.State != ContractTorrentState.Error || snapshot.ErrorMessage != heldMessage)
                {
                    snapshot.State = ContractTorrentState.Error; snapshot.ErrorMessage = heldMessage;
                    snapshot.ConnectedPeerCount = 0; snapshot.DownloadRateBytesPerSecond = 0; snapshot.UploadRateBytesPerSecond = 0;
                    await torrentStateStore.UpdateAsync(snapshot, token);
                }
                // The ordinary history service creates the row if admission/restart was interrupted before history creation.
                await torrentHistoryService.ObserveSnapshotAsync(snapshot, token);
            },
            async () =>
            {
                await RemoveManagedTorrentAsync(snapshot.TorrentId, manager, token);
                await torrentStateStore.DeleteAsync(snapshot.TorrentId, token);
            }, token);
        InvalidateTickSnapshot(snapshot.TorrentId);
        if (!held && snapshot.ErrorMessage == heldMessage)
        {
            snapshot.State = snapshot.DesiredState == TorrentDesiredState.Paused ? ContractTorrentState.Paused : ContractTorrentState.Queued;
            snapshot.ErrorMessage = null;
            await torrentStateStore.UpdateAsync(snapshot, token);
            await torrentHistoryService.ObserveSnapshotAsync(snapshot, token);
        }
        return held;
    }

    private static IReadOnlyList<TorrentCompletionObservedFilePaths>? GetObservedFilePaths(TorrentManager? manager)
    {
        var observedFiles = manager is null || manager.Files.Count == 0
                ? null
                : manager.Files
                         .Where(file => !string.IsNullOrWhiteSpace(file.DownloadCompleteFullPath))
                         .Select(
                              file => new TorrentCompletionObservedFilePaths
                              {
                                  CompletePath = Path.GetFullPath(file.DownloadCompleteFullPath),
                              }
                          )
                         .ToArray();

        return observedFiles;
    }

    private static bool ShouldAutoRequeueFinalizationTimeout(TorrentSnapshot snapshot,
        TorrentCompletionFinalizationCheckResult? finalizationResult)
    {
        return snapshot.CompletionCallbackState == TorrentCompletionCallbackState.TimedOut &&
               snapshot.CompletionCallbackInvokedAtUtc is null &&
               !string.IsNullOrWhiteSpace(snapshot.CompletionCallbackLastError) &&
               TorrentCompletionCallbackDiagnostics.IsFinalizationVisibilityTimeout(snapshot.CompletionCallbackLastError) &&
               finalizationResult?.IsReady == true;
    }

    private static bool ShouldEvaluateTimedOutFinalization(TorrentSnapshot snapshot)
    {
        return snapshot.CompletionCallbackState == TorrentCompletionCallbackState.TimedOut &&
               snapshot.CompletionCallbackInvokedAtUtc is null &&
               TorrentCompletionCallbackDiagnostics.IsFinalizationVisibilityTimeout(
                   snapshot.CompletionCallbackLastError
               );
    }

    private static bool ShouldEvaluateCompletionFinalization(
        DateTimeOffset? previousCompletedAtUtc,
        TorrentSnapshot snapshot)
    {
        return previousCompletedAtUtc is null &&
               snapshot.CompletedAtUtc is not null &&
               (snapshot.State is ContractTorrentState.Completed or ContractTorrentState.Seeding or
                       ContractTorrentState.Queued) &&
               snapshot.InvokeCompletionCallback &&
               !string.IsNullOrWhiteSpace(snapshot.CompletionCallbackLabel) &&
               snapshot.CompletionCallbackState is null;
    }

    private static bool CanSkipCompletedSynchronization(TorrentSnapshot snapshot, TorrentManager manager)
    {
        if (snapshot.State != ContractTorrentState.Completed || !IsManagerStoppedForCompletion(manager))
        {
            return false;
        }

        if (!snapshot.InvokeCompletionCallback || string.IsNullOrWhiteSpace(snapshot.CompletionCallbackLabel))
        {
            return true;
        }

        return snapshot.CompletionCallbackState switch
        {
            TorrentCompletionCallbackState.WaitingForFeedback =>
                    snapshot.CompletionCallbackInvokedAtUtc is not null,
            TorrentCompletionCallbackState.Invoked or
            TorrentCompletionCallbackState.Failed => true,
            TorrentCompletionCallbackState.TimedOut =>
                    !TorrentCompletionCallbackDiagnostics.IsFinalizationVisibilityTimeout(
                        snapshot.CompletionCallbackLastError
                    ),
            _ => false,
        };
    }

    private TorrentManager? TryGetManager(Guid torrentId)
    {
        return _managers.GetValueOrDefault(torrentId);
    }

    private async Task MeasureStorageOperationAsync(
        string operation,
        Guid torrentId,
        Func<Task> action)
    {
        await MeasureStorageOperationAsync(
            operation,
            torrentId,
            async () =>
            {
                await action();
                return true;
            }
        );
    }

    private async Task<T> MeasureStorageOperationAsync<T>(
        string operation,
        Guid torrentId,
        Func<Task<T>> action)
    {
        var stopwatch = System.Diagnostics.Stopwatch.StartNew();
        var outcome = "succeeded";
        try
        {
            return await action();
        }
        catch
        {
            outcome = "failed";
            throw;
        }
        finally
        {
            stopwatch.Stop();
            await durationDiagnostics.RecordIfSlowAsync(
                "storage",
                operation,
                stopwatch.Elapsed,
                RuntimeOperationDurationDiagnostics.StorageSlowThreshold,
                outcome,
                torrentId
            );
        }
    }

    private async Task<T> MeasureMonoTorrentOperationAsync<T>(
        string operation,
        Guid? torrentId,
        string? torrentName,
        Func<Task<T>> action)
    {
        var stopwatch = System.Diagnostics.Stopwatch.StartNew();
        var outcome = "succeeded";
        try
        {
            return await action();
        }
        catch
        {
            outcome = "failed";
            throw;
        }
        finally
        {
            stopwatch.Stop();
            await durationDiagnostics.RecordIfSlowAsync(
                "monotorrent",
                operation,
                stopwatch.Elapsed,
                RuntimeOperationDurationDiagnostics.MonoTorrentSlowThreshold,
                outcome,
                torrentId,
                new { TorrentName = torrentName }
            );
        }
    }

    private async Task ExecuteRecoveryActionAsync<TDecision>(
        string recoveryKind,
        string action,
        TorrentSnapshot snapshot,
        ConcurrentDictionary<Guid, int> attemptCounts,
        Func<Task> operation,
        TDecision decision)
    {
        var attemptNumber = attemptCounts.AddOrUpdate(snapshot.TorrentId, 1, (_, count) => count + 1);
        var stopwatch = System.Diagnostics.Stopwatch.StartNew();
        var outcome = "succeeded";
        try
        {
            await operation();
        }
        catch
        {
            outcome = "failed";
            throw;
        }
        finally
        {
            stopwatch.Stop();
            await durationDiagnostics.WriteRecoveryActionCompletedAsync(
                recoveryKind,
                action,
                attemptNumber,
                stopwatch.Elapsed,
                outcome,
                snapshot.TorrentId,
                snapshot.Name,
                decision
            );
        }
    }

    private Guid? GetTorrentId(TorrentManager manager)
    {
        return _torrentIdsByManager.TryGetValue(manager, out var torrentId) ? torrentId : null;
    }

    private async Task MeasureMonoTorrentOperationAsync(
        string operation,
        Guid? torrentId,
        string? torrentName,
        Func<Task> action)
    {
        await MeasureMonoTorrentOperationAsync(
            operation,
            torrentId,
            torrentName,
            async () =>
            {
                await action();
                return true;
            }
        );
    }

    private sealed record PendingCallbackWork(
        TorrentSnapshot Snapshot,
        IReadOnlyList<TorrentCompletionObservedFilePaths>? ObservedFiles,
        TorrentCompletionFinalizationCheckResult? FinalizationResult,
        bool EngineStopReady = true);

    private sealed record SeedingPolicyApplicationResult(TorrentSnapshot Snapshot, bool EngineStopReady);

    private enum DownloadRotationYieldOutcome
    {
        Yielded,
        NoLongerEligible,
        StopFailed,
    }
}
