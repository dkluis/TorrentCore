using Microsoft.AspNetCore.Http;
using TorrentCore.Contracts.Torrents;

namespace TorrentCore.Service.Application;

public sealed class ServiceOperationException(string code, string message, int statusCode, string? target = null)
        : Exception(message)
{
    public string  Code       { get; } = code;
    public int     StatusCode { get; } = statusCode;
    public string? Target     { get; } = target;

    /// <summary>For <c>duplicate_magnet</c>: the torrent already on this host with the same info hash.</summary>
    public Guid? ExistingTorrentId { get; init; }

    /// <summary>For <c>duplicate_magnet</c>: that torrent's state, when it could still be read.</summary>
    public TorrentState? ExistingTorrentState { get; init; }

    // The reply names the torrent already on the host (operator, 2026-12-06), so a caller such as TVMaze can report
    // "already in TorrentCore" instead of "added".
    public static ServiceOperationException DuplicateMagnet(Guid existingTorrentId, TorrentState? existingTorrentState)
    {
        return new ServiceOperationException(
            "duplicate_magnet", "A torrent with the same info hash already exists on this host.",
            StatusCodes.Status409Conflict, "MagnetUri")
        {
            ExistingTorrentId    = existingTorrentId,
            ExistingTorrentState = existingTorrentState,
        };
    }
}
