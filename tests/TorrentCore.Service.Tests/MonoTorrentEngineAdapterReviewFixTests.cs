using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using TorrentCore.Contracts.Diagnostics;
using TorrentCore.Contracts.Torrents;
using TorrentCore.Core.Torrents;
using TorrentCore.Persistence.Sqlite.Torrents;
using TorrentCore.Service.Configuration;
using TorrentCore.Service.Engine;

namespace TorrentCore.Service.Tests;

public sealed class MonoTorrentEngineAdapterReviewFixTests
{
    [Fact]
    public async Task AddMagnet_WhenDatabaseInsertFails_ReleasesEngineManagerSoTheSameMagnetCanBeAddedAgain()
    {
        var rootPath = CreateTempRootPath();
        try
        {
            var store = new ControllableTorrentStateStore();
            await using var factory = CreateFactory(rootPath, new TorrentExecutionGate(), store);
            using var client = factory.CreateClient();

            store.FailInserts = true;
            using (var failedResponse = await PostMagnetAsync(client, InfoHashA, "Insert Failure"))
            {
                Assert.False(failedResponse.IsSuccessStatusCode);
            }

            store.FailInserts = false;
            using var retryResponse = await PostMagnetAsync(client, InfoHashA, "Insert Failure");

            Assert.Equal(HttpStatusCode.Created, retryResponse.StatusCode);
        }
        finally
        {
            DeleteTempRootPath(rootPath);
        }
    }

    [Fact]
    public async Task Remove_IncompleteTorrentThatFailedToLoad_RemovesRecordAndDeletesItsData()
    {
        var rootPath = CreateTempRootPath();
        try
        {
            var gate = new TorrentExecutionGate(initiallyOpen: false);
            await using var factory = CreateFactory(rootPath, gate, new ControllableTorrentStateStore());
            using var client = factory.CreateClient();
            var torrentId = await AddMagnetAsync(client, InfoHashA, "Unloaded Incomplete");
            var savePath = (await GetTorrentAsync(client, torrentId)).SavePath;
            Directory.CreateDirectory(savePath);
            await File.WriteAllTextAsync(Path.Combine(savePath, "preallocated.mkv"), "incomplete");
            await CorruptMagnetAsync(factory, torrentId);

            await ActivateAndOpenAsync(factory, gate);
            var unloaded = await GetTorrentAsync(client, torrentId);
            Assert.Equal(TorrentState.Error, unloaded.State);

            using var removeResponse = await client.PostAsJsonAsync(
                $"api/torrents/{torrentId:D}/remove", new RemoveTorrentRequest { DeleteData = false });

            Assert.Equal(HttpStatusCode.OK, removeResponse.StatusCode);
            var result = await removeResponse.Content.ReadFromJsonAsync<TorrentActionResultDto>();
            Assert.True(result!.DataDeleted);
            await WaitForAsync(() => Task.FromResult(!Directory.Exists(savePath)), TimeSpan.FromSeconds(10));
            using var getResponse = await client.GetAsync($"api/torrents/{torrentId:D}");
            Assert.Equal(HttpStatusCode.NotFound, getResponse.StatusCode);
        }
        finally
        {
            DeleteTempRootPath(rootPath);
        }
    }

    [Fact]
    public async Task Remove_CompletedTorrentThatFailedToLoad_RemovesRecordAndKeepsItsData()
    {
        var rootPath = CreateTempRootPath();
        try
        {
            var gate = new TorrentExecutionGate(initiallyOpen: false);
            await using var factory = CreateFactory(rootPath, gate, new ControllableTorrentStateStore());
            using var client = factory.CreateClient();
            var torrentId = await AddMagnetAsync(client, InfoHashA, "Unloaded Completed");
            var savePath = (await GetTorrentAsync(client, torrentId)).SavePath;
            Directory.CreateDirectory(savePath);
            var payloadFile = Path.Combine(savePath, "finished.mkv");
            await File.WriteAllTextAsync(payloadFile, "finished");
            await ExecuteSqlAsync(
                factory,
                "UPDATE torrents SET state = 'Completed', progress_percent = 100, completed_at_utc = $now WHERE torrent_id = $id",
                torrentId);
            await CorruptMagnetAsync(factory, torrentId);

            await ActivateAndOpenAsync(factory, gate);

            using var removeResponse = await client.PostAsJsonAsync(
                $"api/torrents/{torrentId:D}/remove", new RemoveTorrentRequest { DeleteData = true });

            Assert.Equal(HttpStatusCode.OK, removeResponse.StatusCode);
            var result = await removeResponse.Content.ReadFromJsonAsync<TorrentActionResultDto>();
            Assert.False(result!.DataDeleted);
            await Task.Delay(TimeSpan.FromMilliseconds(500));
            Assert.True(File.Exists(payloadFile));
            using var getResponse = await client.GetAsync($"api/torrents/{torrentId:D}");
            Assert.Equal(HttpStatusCode.NotFound, getResponse.StatusCode);
        }
        finally
        {
            DeleteTempRootPath(rootPath);
        }
    }

    [Fact]
    public async Task ManualMetadataReset_WhenReAddFails_LeavesTorrentInErrorAndRemovable()
    {
        var rootPath = CreateTempRootPath();
        try
        {
            var gate = new TorrentExecutionGate();
            await using var factory = CreateFactory(rootPath, gate, new ControllableTorrentStateStore());
            using var client = factory.CreateClient();
            var torrentId = await AddMagnetAsync(client, InfoHashA, "Reset Failure");
            await WaitForAsync(
                async () => (await GetTorrentAsync(client, torrentId)).State == TorrentState.ResolvingMetadata,
                TimeSpan.FromSeconds(10));
            await CorruptMagnetAsync(factory, torrentId);

            using var resetResponse = await client.PostAsync($"api/torrents/{torrentId:D}/metadata/reset", null);

            Assert.Equal(HttpStatusCode.Conflict, resetResponse.StatusCode);
            var problem = await resetResponse.Content.ReadFromJsonAsync<System.Text.Json.JsonElement>();
            Assert.Equal("metadata_reset_failed", problem.GetProperty("code").GetString());
            var afterReset = await GetTorrentAsync(client, torrentId);
            Assert.Equal(TorrentState.Error, afterReset.State);
            Assert.False(string.IsNullOrWhiteSpace(afterReset.ErrorMessage));

            using var removeResponse = await client.PostAsJsonAsync(
                $"api/torrents/{torrentId:D}/remove", new RemoveTorrentRequest { DeleteData = false });
            Assert.Equal(HttpStatusCode.OK, removeResponse.StatusCode);
        }
        finally
        {
            DeleteTempRootPath(rootPath);
        }
    }

    [Fact]
    public async Task Synchronize_WhenOneTorrentFails_ProcessesTheOthersAndLogsTheFailureOnce()
    {
        var rootPath = CreateTempRootPath();
        try
        {
            var gate = new TorrentExecutionGate();
            var store = new ControllableTorrentStateStore();
            await using var factory = CreateFactory(rootPath, gate, store);
            using var client = factory.CreateClient();
            var failingId = await AddMagnetAsync(client, InfoHashA, "Failing Torrent");
            var healthyId = await AddMagnetAsync(client, InfoHashB, "Healthy Torrent");
            var adapter = factory.Services.GetRequiredService<MonoTorrentEngineAdapter>();
            foreach (var torrentId in new[] { failingId, healthyId })
            {
                await ExecuteSqlAsync(
                    factory, "UPDATE torrents SET desired_state = 'Paused' WHERE torrent_id = $id", torrentId);
            }

            store.FailUpdatesFor = failingId;

            await adapter.SynchronizeAsync(CancellationToken.None);
            await adapter.SynchronizeAsync(CancellationToken.None);

            store.FailUpdatesFor = null;
            var healthy = await store.GetAsync(healthyId, CancellationToken.None);
            Assert.Equal(TorrentState.Paused, healthy!.State);
            var logs = await client.GetFromJsonAsync<IReadOnlyList<ActivityLogEntryDto>>(
                $"api/logs?take=200&torrentId={failingId:D}");
            Assert.Single(logs!, log => log.EventType == "torrent.sync.failed");
        }
        finally
        {
            DeleteTempRootPath(rootPath);
        }
    }

    [Fact]
    public async Task Synchronize_SteadyStateTick_ReadsTheTorrentListOnceAndWritesNothing()
    {
        var rootPath = CreateTempRootPath();
        try
        {
            var store = new ControllableTorrentStateStore();
            await using var factory = CreateFactory(rootPath, new TorrentExecutionGate(), store);
            using var client = factory.CreateClient();
            await AddMagnetAsync(client, InfoHashA, "Steady A");
            await AddMagnetAsync(client, InfoHashB, "Steady B");
            await AddMagnetAsync(client, InfoHashC, "Steady C");
            var adapter = factory.Services.GetRequiredService<MonoTorrentEngineAdapter>();
            await SettleAsync(adapter, store);

            store.ResetCounts();
            await adapter.SynchronizeAsync(CancellationToken.None);

            Assert.Equal(1, store.ListCount);
            Assert.Equal(0, store.GetCount);
            Assert.Equal(0, store.UpdateCount);
        }
        finally
        {
            DeleteTempRootPath(rootPath);
        }
    }

    [Fact]
    public async Task LastActivity_AdvancesOnlyForRealActivityOrOperatorActions()
    {
        var rootPath = CreateTempRootPath();
        try
        {
            var store = new ControllableTorrentStateStore();
            await using var factory = CreateFactory(rootPath, new TorrentExecutionGate(), store);
            using var client = factory.CreateClient();
            var torrentId = await AddMagnetAsync(client, InfoHashA, "Activity");
            var adapter = factory.Services.GetRequiredService<MonoTorrentEngineAdapter>();
            await SettleAsync(adapter, store);
            var settled = (await store.GetAsync(torrentId, CancellationToken.None))!.LastActivityAtUtc;

            await Task.Delay(TimeSpan.FromMilliseconds(1_100));
            await adapter.SynchronizeAsync(CancellationToken.None);
            Assert.Equal(settled, (await store.GetAsync(torrentId, CancellationToken.None))!.LastActivityAtUtc);

            using (var refreshResponse = await client.PostAsync($"api/torrents/{torrentId:D}/metadata/refresh", null))
            {
                refreshResponse.EnsureSuccessStatusCode();
            }

            Assert.True((await store.GetAsync(torrentId, CancellationToken.None))!.LastActivityAtUtc > settled);
        }
        finally
        {
            DeleteTempRootPath(rootPath);
        }
    }

    [Fact]
    public async Task ManualMetadataReset_UpdatesHistoryImmediately()
    {
        var rootPath = CreateTempRootPath();
        try
        {
            var store = new ControllableTorrentStateStore();
            await using var factory = CreateFactory(rootPath, new TorrentExecutionGate(), store);
            using var client = factory.CreateClient();
            var torrentId = await AddMagnetAsync(client, InfoHashA, "Reset History");
            await WaitForAsync(
                async () => (await GetTorrentAsync(client, torrentId)).State == TorrentState.ResolvingMetadata,
                TimeSpan.FromSeconds(10));
            var before = await client.GetFromJsonAsync<TorrentCore.Contracts.History.TorrentHistoryDetailDto>(
                $"api/history/by-torrent/{torrentId:D}");
            await Task.Delay(TimeSpan.FromMilliseconds(1_100));

            using (var resetResponse = await client.PostAsync($"api/torrents/{torrentId:D}/metadata/reset", null))
            {
                resetResponse.EnsureSuccessStatusCode();
            }

            var after = await client.GetFromJsonAsync<TorrentCore.Contracts.History.TorrentHistoryDetailDto>(
                $"api/history/by-torrent/{torrentId:D}");
            Assert.True(after!.LastUpdatedAt > before!.LastUpdatedAt);
        }
        finally
        {
            DeleteTempRootPath(rootPath);
        }
    }

    private const string InfoHashA = "1111111111111111111111111111111111111111";
    private const string InfoHashB = "2222222222222222222222222222222222222222";
    private const string InfoHashC = "3333333333333333333333333333333333333333";

    private static async Task SettleAsync(MonoTorrentEngineAdapter adapter, ControllableTorrentStateStore store)
    {
        // Engine state moves through Starting/Metadata right after admission; tick until a tick writes nothing.
        for (var attempt = 0; attempt < 20; attempt++)
        {
            store.ResetCounts();
            await adapter.SynchronizeAsync(CancellationToken.None);
            if (store.UpdateCount == 0)
            {
                return;
            }

            await Task.Delay(TimeSpan.FromMilliseconds(100));
        }

        Assert.Fail("Ticks kept writing torrent snapshots; the steady state was never reached.");
    }

    private static WebApplicationFactory<Program> CreateFactory(
        string rootPath,
        TorrentExecutionGate executionGate,
        ControllableTorrentStateStore store)
    {
        var portOffset = Random.Shared.Next(0, 5_000);
        return new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
        {
            builder.ConfigureAppConfiguration((_, configurationBuilder) =>
            {
                configurationBuilder.AddInMemoryCollection(
                    new Dictionary<string, string?>
                    {
                        [$"{TorrentCoreServiceOptions.SectionName}:EngineMode"] = TorrentEngineMode.MonoTorrent.ToString(),
                        [$"{TorrentCoreServiceOptions.SectionName}:DownloadRootPath"] = Path.Combine(rootPath, "downloads"),
                        [$"{TorrentCoreServiceOptions.SectionName}:StorageRootPath"] = Path.Combine(rootPath, "storage"),
                        [$"{TorrentCoreServiceOptions.SectionName}:EngineListenPort"] = (40_000 + portOffset).ToString(),
                        [$"{TorrentCoreServiceOptions.SectionName}:EngineDhtPort"] = (50_000 + portOffset).ToString(),
                        [$"{TorrentCoreServiceOptions.SectionName}:EngineAllowPortForwarding"] = bool.FalseString,
                        [$"{TorrentCoreServiceOptions.SectionName}:EngineAllowLocalPeerDiscovery"] = bool.FalseString,
                        [$"{TorrentCoreServiceOptions.SectionName}:RuntimeTickIntervalMilliseconds"] = "3600000",
                    }
                );
            });
            builder.ConfigureTestServices(services =>
            {
                services.RemoveAll<TorrentExecutionGate>();
                services.AddSingleton(executionGate);
                services.RemoveAll<ITorrentStateStore>();
                services.AddSingleton<ITorrentStateStore>(serviceProvider =>
                {
                    var paths = serviceProvider.GetRequiredService<ResolvedTorrentCoreServicePaths>();
                    store.Inner = new SqliteTorrentStateStore(paths.DatabaseFilePath);
                    return store;
                });
            });
        });
    }

    private static Task<HttpResponseMessage> PostMagnetAsync(HttpClient client, string infoHash, string displayName)
        => client.PostAsJsonAsync(
            "api/torrents",
            new AddMagnetRequest
            {
                MagnetUri = $"magnet:?xt=urn:btih:{infoHash}&dn={Uri.EscapeDataString(displayName)}",
            });

    private static async Task<Guid> AddMagnetAsync(HttpClient client, string infoHash, string displayName)
    {
        using var response = await PostMagnetAsync(client, infoHash, displayName);
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var added = await response.Content.ReadFromJsonAsync<TorrentDetailDto>();
        return Assert.IsType<TorrentDetailDto>(added).TorrentId;
    }

    private static async Task<TorrentDetailDto> GetTorrentAsync(HttpClient client, Guid torrentId)
        => Assert.IsType<TorrentDetailDto>(
            await client.GetFromJsonAsync<TorrentDetailDto>($"api/torrents/{torrentId:D}"));

    private static async Task ActivateAndOpenAsync(WebApplicationFactory<Program> factory, TorrentExecutionGate gate)
    {
        await factory.Services.GetRequiredService<IMonoTorrentLifecycle>().ActivateAsync(CancellationToken.None);
        gate.Open();
    }

    private static Task CorruptMagnetAsync(WebApplicationFactory<Program> factory, Guid torrentId)
        => ExecuteSqlAsync(factory, "UPDATE torrents SET magnet_uri = 'not-a-magnet-uri' WHERE torrent_id = $id", torrentId);

    private static async Task ExecuteSqlAsync(WebApplicationFactory<Program> factory, string sql, Guid torrentId)
    {
        var paths = factory.Services.GetRequiredService<ResolvedTorrentCoreServicePaths>();
        await using var connection = new SqliteConnection($"Data Source={paths.DatabaseFilePath}");
        await connection.OpenAsync();
        var command = connection.CreateCommand();
        command.CommandText = sql;
        command.Parameters.AddWithValue("$id", torrentId.ToString());
        command.Parameters.AddWithValue("$now", DateTimeOffset.UtcNow.ToString("O"));
        Assert.Equal(1, await command.ExecuteNonQueryAsync());
    }

    private static async Task WaitForAsync(Func<Task<bool>> condition, TimeSpan timeout)
    {
        var deadline = DateTimeOffset.UtcNow + timeout;
        while (!await condition())
        {
            Assert.True(DateTimeOffset.UtcNow < deadline, "Condition was not met before the timeout.");
            await Task.Delay(50);
        }
    }

    private static string CreateTempRootPath()
    {
        var path = Path.Combine(Path.GetTempPath(), $"torrentcore-review-fixes-{Guid.NewGuid():N}");
        Directory.CreateDirectory(path);
        return path;
    }

    private static void DeleteTempRootPath(string path)
    {
        if (Directory.Exists(path))
        {
            Directory.Delete(path, recursive: true);
        }
    }

    internal sealed class ControllableTorrentStateStore : ITorrentStateStore
    {
        private int _getCount;
        private int _listCount;
        private int _updateCount;

        public ITorrentStateStore Inner { private get; set; } = null!;
        public bool FailInserts { get; set; }
        public Guid? FailUpdatesFor { get; set; }
        public int GetCount => Volatile.Read(ref _getCount);
        public int ListCount => Volatile.Read(ref _listCount);
        public int UpdateCount => Volatile.Read(ref _updateCount);

        public void ResetCounts()
        {
            Interlocked.Exchange(ref _getCount, 0);
            Interlocked.Exchange(ref _listCount, 0);
            Interlocked.Exchange(ref _updateCount, 0);
        }

        public Task EnsureInitializedAsync(CancellationToken cancellationToken)
            => Inner.EnsureInitializedAsync(cancellationToken);

        public Task<int> CountAsync(CancellationToken cancellationToken)
            => Inner.CountAsync(cancellationToken);

        public Task<Guid?> FindTorrentIdByInfoHashAsync(string infoHash, CancellationToken cancellationToken)
            => Inner.FindTorrentIdByInfoHashAsync(infoHash, cancellationToken);

        public async Task<IReadOnlyList<TorrentSnapshot>> ListAsync(CancellationToken cancellationToken)
        {
            Interlocked.Increment(ref _listCount);
            return await Inner.ListAsync(cancellationToken);
        }

        public Task<TorrentSnapshot?> GetAsync(Guid torrentId, CancellationToken cancellationToken)
        {
            Interlocked.Increment(ref _getCount);
            return Inner.GetAsync(torrentId, cancellationToken);
        }

        public Task InsertAsync(TorrentSnapshot torrent, CancellationToken cancellationToken)
            => FailInserts
                ? Task.FromException(new IOException("Injected snapshot insert failure."))
                : Inner.InsertAsync(torrent, cancellationToken);

        public Task UpdateAsync(TorrentSnapshot torrent, CancellationToken cancellationToken)
        {
            Interlocked.Increment(ref _updateCount);
            return FailUpdatesFor == torrent.TorrentId
                ? Task.FromException(new IOException("Injected snapshot update failure."))
                : Inner.UpdateAsync(torrent, cancellationToken);
        }

        public Task UpdateCompletionCallbackAsync(TorrentSnapshot torrent, DateTimeOffset? lastActivityAtUtc,
            CancellationToken cancellationToken)
        {
            Interlocked.Increment(ref _updateCount);
            return Inner.UpdateCompletionCallbackAsync(torrent, lastActivityAtUtc, cancellationToken);
        }

        public Task<long?> AssignNextOrdinaryQueueOrderAsync(Guid torrentId, CancellationToken cancellationToken)
            => Inner.AssignNextOrdinaryQueueOrderAsync(torrentId, cancellationToken);

        public Task<long?> AssignNextPriorityQueueOrderAsync(Guid torrentId, int priorityMetadataAttempts,
            CancellationToken cancellationToken)
            => Inner.AssignNextPriorityQueueOrderAsync(torrentId, priorityMetadataAttempts, cancellationToken);

        public Task<bool> YieldPriorityMetadataAttemptAsync(Guid torrentId, int remainingAttempts,
            CancellationToken cancellationToken)
            => Inner.YieldPriorityMetadataAttemptAsync(torrentId, remainingAttempts, cancellationToken);

        public Task<bool> SetQueueHeldAsync(Guid torrentId, bool isHeld, CancellationToken cancellationToken)
            => Inner.SetQueueHeldAsync(torrentId, isHeld, cancellationToken);

        public Task<bool> ClearPriorityQueueOrderAsync(Guid torrentId, CancellationToken cancellationToken)
            => Inner.ClearPriorityQueueOrderAsync(torrentId, cancellationToken);

        public Task<int> ReleaseQueueHoldsAsync(IReadOnlyList<Guid> torrentIds, CancellationToken cancellationToken)
            => Inner.ReleaseQueueHoldsAsync(torrentIds, cancellationToken);

        public Task<TorrentSnapshot?> ResumeWithQueueIntentAsync(Guid torrentId, TorrentQueueResumeMode mode,
            DateTimeOffset resumedAtUtc, int priorityMetadataAttempts, CancellationToken cancellationToken)
            => Inner.ResumeWithQueueIntentAsync(torrentId, mode, resumedAtUtc, priorityMetadataAttempts, cancellationToken);

        public Task DeleteAsync(Guid torrentId, CancellationToken cancellationToken)
            => Inner.DeleteAsync(torrentId, cancellationToken);
    }
}
