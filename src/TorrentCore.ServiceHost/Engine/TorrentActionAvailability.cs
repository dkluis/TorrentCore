using TorrentCore.Contracts.Torrents;
using TorrentCore.Core.Torrents;

namespace TorrentCore.Service.Engine;

/// <summary>Whether a torrent action is allowed now and, when it is not, the reason shown to the operator.</summary>
internal readonly record struct TorrentActionAvailabilityItem(bool Allowed, string? UnavailableReason)
{
    public static TorrentActionAvailabilityItem Available { get; } = new(true, null);

    public static TorrentActionAvailabilityItem Unavailable(string reason) => new(false, reason);
}

internal sealed record TorrentActionAvailabilitySet(
    TorrentActionAvailabilityItem Pause,
    TorrentActionAvailabilityItem Resume,
    TorrentActionAvailabilityItem MakeNext,
    TorrentActionAvailabilityItem Hold,
    TorrentActionAvailabilityItem ReleaseHold,
    TorrentActionAvailabilityItem ResumeNext,
    TorrentActionAvailabilityItem ResumeOnHold,
    TorrentActionAvailabilityItem RefreshMetadata,
    TorrentActionAvailabilityItem ResetMetadataSession,
    TorrentActionAvailabilityItem RetryCompletionCallback,
    TorrentActionAvailabilityItem Remove);

/// <summary>
/// The rules for each torrent action and the operator reasons when an action is unavailable (UI-001 A-02, wording
/// agreed 2026-12-06). Both engine adapters use these rules for their flags and for refusing an action; a refusal
/// carries the same sentence as the flag (operator, 2026-12-06), so Native, WebUI2, and TVMaze show one reason.
/// </summary>
internal static class TorrentActionAvailability
{
    public const string AutomaticMetadataResetRunning = "An automatic metadata reset is already running.";

    public const string PauseReason = "Only a torrent that is resolving metadata, queued, or downloading can be paused.";
    public const string ResumeReason = "Only a paused torrent or one in error can be resumed.";
    public const string MakeNextReason = "Only a queued, unfinished torrent can be made next.";
    public const string AlreadyNextReason = "This torrent is already next.";
    public const string HoldReason = "Only a queued, unfinished torrent can be held.";
    public const string AlreadyOnHoldReason = "This torrent is already on hold.";
    public const string ReleaseHoldReason = "Only a queued, unfinished torrent can be released.";
    public const string NotOnHoldReason = "This torrent is not on hold.";
    public const string ResumeNextReason = "Only a paused, unfinished torrent can be resumed next.";
    public const string ResumeOnHoldReason = "Only a paused, unfinished torrent can be resumed on hold.";
    public const string RefreshMetadataReason = "Only a torrent that is resolving metadata can refresh its metadata.";
    public const string ResetMetadataSessionReason =
        "Only a torrent that is resolving metadata can reset its metadata session.";
    public const string RetryCompletionCallbackReason = "Only a failed or timed-out completion callback can be retried.";
    public const string RemoveReason = "This torrent is already removed.";

    // Pause is not offered while waiting for file completion or seeding (operator, 2026-12-06): waiting for file
    // completion is the automatic step before the TVMaze hand-off, and seeding stops through the seeding setting.
    public static bool CanPause(TorrentState state)
    {
        return state is TorrentState.ResolvingMetadata or TorrentState.Queued or TorrentState.Downloading;
    }

    public static bool CanResume(TorrentState state) => state is TorrentState.Paused or TorrentState.Error;

    public static bool CanRefreshMetadata(TorrentState state) => state == TorrentState.ResolvingMetadata;

    public static bool CanRetryCompletionCallback(TorrentCompletionCallbackState? callbackState)
    {
        return callbackState is TorrentCompletionCallbackState.Failed or TorrentCompletionCallbackState.TimedOut;
    }

    public static bool CanRemove(TorrentState state) => state is not TorrentState.Removed;

    public static TorrentActionAvailabilitySet For(TorrentSnapshot snapshot, bool automaticMetadataResetRunning)
    {
        var capabilities = TorrentQueuePolicy.GetCapabilities(snapshot);
        var queuedIncomplete = capabilities.CanHold || capabilities.CanReleaseHold;
        var pausedIncomplete = capabilities.CanResumeNext;

        return new TorrentActionAvailabilitySet(
            Pause: StateRule(CanPause(snapshot.State), PauseReason, automaticMetadataResetRunning),
            Resume: StateRule(CanResume(snapshot.State), ResumeReason, automaticMetadataResetRunning),
            MakeNext: capabilities.CanMakeNext
                ? TorrentActionAvailabilityItem.Available
                : TorrentActionAvailabilityItem.Unavailable(queuedIncomplete ? AlreadyNextReason : MakeNextReason),
            Hold: capabilities.CanHold
                ? TorrentActionAvailabilityItem.Available
                : TorrentActionAvailabilityItem.Unavailable(queuedIncomplete ? AlreadyOnHoldReason : HoldReason),
            ReleaseHold: capabilities.CanReleaseHold
                ? TorrentActionAvailabilityItem.Available
                : TorrentActionAvailabilityItem.Unavailable(queuedIncomplete ? NotOnHoldReason : ReleaseHoldReason),
            ResumeNext: pausedIncomplete
                ? TorrentActionAvailabilityItem.Available
                : TorrentActionAvailabilityItem.Unavailable(ResumeNextReason),
            ResumeOnHold: capabilities.CanResumeOnHold
                ? TorrentActionAvailabilityItem.Available
                : TorrentActionAvailabilityItem.Unavailable(ResumeOnHoldReason),
            RefreshMetadata: StateRule(
                CanRefreshMetadata(snapshot.State), RefreshMetadataReason, automaticMetadataResetRunning),
            ResetMetadataSession: StateRule(
                CanRefreshMetadata(snapshot.State), ResetMetadataSessionReason, automaticMetadataResetRunning),
            RetryCompletionCallback: CanRetryCompletionCallback(snapshot.CompletionCallbackState)
                ? TorrentActionAvailabilityItem.Available
                : TorrentActionAvailabilityItem.Unavailable(RetryCompletionCallbackReason),
            // The Service refuses Remove too while an automatic metadata reset runs (operator, 2026-12-06).
            Remove: StateRule(CanRemove(snapshot.State), RemoveReason, automaticMetadataResetRunning)
        );
    }

    /// <summary>
    /// The reason a refusal of <paramref name="action"/> gives: the flag's reason for the torrent as it is, or the
    /// action's state reason when the torrent changed between the check and the change.
    /// </summary>
    public static string RefusalReason(TorrentSnapshot snapshot, string action)
    {
        var actions = For(snapshot, automaticMetadataResetRunning: false);
        var (item, stateReason) = action switch
        {
            "pause"                     => (actions.Pause, PauseReason),
            "resume"                    => (actions.Resume, ResumeReason),
            "make_next"                 => (actions.MakeNext, MakeNextReason),
            "hold"                      => (actions.Hold, HoldReason),
            "release_hold"              => (actions.ReleaseHold, ReleaseHoldReason),
            "resume_next"               => (actions.ResumeNext, ResumeNextReason),
            "resume_on_hold"            => (actions.ResumeOnHold, ResumeOnHoldReason),
            "refresh_metadata"          => (actions.RefreshMetadata, RefreshMetadataReason),
            "reset_metadata_session"    => (actions.ResetMetadataSession, ResetMetadataSessionReason),
            "retry_completion_callback" => (actions.RetryCompletionCallback, RetryCompletionCallbackReason),
            _ => throw new ArgumentOutOfRangeException(nameof(action), action, "Unknown torrent action."),
        };
        return item.UnavailableReason ?? stateReason;
    }

    // The state reason comes first; a state that allows the action is still refused while an automatic metadata
    // reset runs, as the Service already refuses it then.
    private static TorrentActionAvailabilityItem StateRule(bool stateAllows, string stateReason, bool resetRunning)
    {
        if (!stateAllows)
        {
            return TorrentActionAvailabilityItem.Unavailable(stateReason);
        }

        return resetRunning
            ? TorrentActionAvailabilityItem.Unavailable(AutomaticMetadataResetRunning)
            : TorrentActionAvailabilityItem.Available;
    }
}
