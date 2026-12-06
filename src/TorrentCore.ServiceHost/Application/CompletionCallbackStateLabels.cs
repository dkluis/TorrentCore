using TorrentCore.Core.Torrents;

namespace TorrentCore.Service.Application;

/// <summary>
/// The operator label for each completion-callback state (UI-001 A-03; the wording Native showed, agreed 2026-12-06).
/// </summary>
internal static class CompletionCallbackStateLabels
{
    private static readonly IReadOnlyDictionary<string, string> Labels =
        new Dictionary<string, string>(StringComparer.Ordinal)
        {
            [nameof(TorrentCompletionCallbackState.PendingFinalization)] = "Waiting For Final Payload",
            [nameof(TorrentCompletionCallbackState.WaitingForFeedback)]  = "Waiting For TVMaze",
            [nameof(TorrentCompletionCallbackState.Invoked)]             = "Final Feedback Received",
            [nameof(TorrentCompletionCallbackState.Failed)]              = "Callback Failed",
            [nameof(TorrentCompletionCallbackState.TimedOut)]            = "Callback Timed Out",
        };

    /// <summary>No state gives no label; a stored state without a label (from an older release) is sent as stored.</summary>
    public static string? For(string? state)
    {
        if (string.IsNullOrWhiteSpace(state))
        {
            return null;
        }

        return Labels.TryGetValue(state, out var label) ? label : state;
    }

    public static string? For(TorrentCompletionCallbackState? state) => For(state?.ToString());
}
