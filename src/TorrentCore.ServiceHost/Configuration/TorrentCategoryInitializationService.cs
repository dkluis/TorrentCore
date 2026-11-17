namespace TorrentCore.Service.Configuration;

public sealed class TorrentCategoryInitializationService(ITorrentCategoryService torrentCategoryService)
    : IHostedService
{
    public async Task StartAsync(CancellationToken cancellationToken)
    {
        await torrentCategoryService.EnsureDefaultCategoriesAsync(cancellationToken);
    }

    public Task StopAsync(CancellationToken cancellationToken) { return Task.CompletedTask; }
}
