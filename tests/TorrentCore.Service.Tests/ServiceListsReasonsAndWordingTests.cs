using Microsoft.AspNetCore.Mvc;
using TorrentCore.Contracts.Parameters;
using TorrentCore.Core.Torrents;
using TorrentCore.Service.Application;
using TorrentCore.Service.Controllers;
using TorrentCore.Service.Engine;
using TorrentCore.Service.Vpn;
using ContractTorrentState = TorrentCore.Contracts.Torrents.TorrentState;

namespace TorrentCore.Service.Tests;

// UI-001 slice 8: allowed values (A-01), action reasons (A-02), and operator wording (A-03).
public sealed class ServiceListsReasonsAndWordingTests
{
    [Fact]
    public void AllowedValues_CoverEveryValueWithTheAgreedLabels()
    {
        var values = AllowedValuesCatalog.Create();

        Assert.Equal(Enum.GetNames<ContractTorrentState>(), values.TorrentStates);
        Assert.Equal(["Active", "Removed", "Abandoned"], values.HistoryOutcomes);
        Assert.Equal(
            [(0, "Debug"), (1, "Information"), (2, "Warning"), (3, "Error"), (4, "Critical")],
            values.LogLevels.Select(level => (level.Value, level.Name))
        );
        Assert.Equal(
            [
                ("Unlimited", "Unlimited"),
                ("StopImmediately", "Stop immediately"),
                ("StopAfterRatio", "Stop after ratio"),
                ("StopAfterTime", "Stop after time"),
                ("StopAfterRatioOrTime", "Stop after ratio or time"),
            ],
            Pairs(values.SeedingStopModes)
        );
        Assert.Equal(
            [("Never", "Never"), ("AfterCompletedMinutes", "After completion delay")],
            Pairs(values.CompletedTorrentCleanupModes)
        );
        Assert.Equal(
            [
                ("PlainTextPreferred", "Plain text preferred"),
                ("EncryptedPreferred", "Encrypted preferred"),
                ("EncryptedRequired", "Encrypted required"),
            ],
            Pairs(values.EngineEncryptionModes)
        );
        Assert.Equal(
            [
                ("Disabled", "Disabled"),
                ("DirectIspOnly", "Direct ISP only"),
                ("AnyValidationFailure", "Any validation failure"),
            ],
            Pairs(values.VpnRecoveryModes)
        );
    }

    [Fact]
    public void AllowedValues_AreServedByTheParametersController()
    {
        // Called directly: the controller reads no storage, so no host (and no database) is started.
        var result = new ParametersController().GetAllowedValues();

        var values = Assert.IsType<AllowedValuesDto>(Assert.IsType<OkObjectResult>(result.Result).Value);
        Assert.Contains("ResolvingMetadata", values.TorrentStates);
        Assert.Equal(5, values.LogLevels.Count);
        Assert.Equal("Stop immediately", values.SeedingStopModes.Single(mode => mode.Value == "StopImmediately").Label);
    }

    [Theory]
    [InlineData(ContractTorrentState.ResolvingMetadata, true)]
    [InlineData(ContractTorrentState.Queued, true)]
    [InlineData(ContractTorrentState.Downloading, true)]
    [InlineData(ContractTorrentState.WaitingForFileCompletion, false)]
    [InlineData(ContractTorrentState.Seeding, false)]
    [InlineData(ContractTorrentState.Paused, false)]
    [InlineData(ContractTorrentState.Completed, false)]
    [InlineData(ContractTorrentState.Error, false)]
    [InlineData(ContractTorrentState.Removed, false)]
    public void Pause_IsOfferedOnlyWhileResolvingMetadataQueuedOrDownloading(ContractTorrentState state, bool allowed)
    {
        var actions = TorrentActionAvailability.For(Snapshot(state), automaticMetadataResetRunning: false);

        Assert.Equal(allowed, TorrentActionAvailability.CanPause(state));
        Assert.Equal(allowed, actions.Pause.Allowed);
        Assert.Equal(
            allowed ? null : "Only a torrent that is resolving metadata, queued, or downloading can be paused.",
            actions.Pause.UnavailableReason
        );
    }

    [Fact]
    public void QueueActions_GiveTheStateReasonOrTheQueueReason()
    {
        var downloading = TorrentActionAvailability.For(Snapshot(ContractTorrentState.Downloading), false);
        Assert.Equal("Only a queued, unfinished torrent can be made next.", downloading.MakeNext.UnavailableReason);
        Assert.Equal("Only a queued, unfinished torrent can be held.", downloading.Hold.UnavailableReason);
        Assert.Equal("Only a queued, unfinished torrent can be released.", downloading.ReleaseHold.UnavailableReason);
        Assert.Equal("Only a paused, unfinished torrent can be resumed next.", downloading.ResumeNext.UnavailableReason);
        Assert.Equal(
            "Only a paused, unfinished torrent can be resumed on hold.",
            downloading.ResumeOnHold.UnavailableReason
        );

        var queued = TorrentActionAvailability.For(Snapshot(ContractTorrentState.Queued), false);
        Assert.True(queued.MakeNext.Allowed);
        Assert.True(queued.Hold.Allowed);
        Assert.Equal("This torrent is not on hold.", queued.ReleaseHold.UnavailableReason);

        var next = Snapshot(ContractTorrentState.Queued);
        next.PriorityQueueOrder = 1;
        Assert.Equal("This torrent is already next.", TorrentActionAvailability.For(next, false).MakeNext.UnavailableReason);

        var held = Snapshot(ContractTorrentState.Queued);
        held.IsQueueHeld = true;
        var heldActions = TorrentActionAvailability.For(held, false);
        Assert.Equal("This torrent is already on hold.", heldActions.Hold.UnavailableReason);
        Assert.True(heldActions.ReleaseHold.Allowed);

        var paused = Snapshot(ContractTorrentState.Paused);
        paused.DesiredState = TorrentDesiredState.Paused;
        var pausedActions = TorrentActionAvailability.For(paused, false);
        Assert.True(pausedActions.Resume.Allowed);
        Assert.True(pausedActions.ResumeNext.Allowed);
        Assert.True(pausedActions.ResumeOnHold.Allowed);
    }

    [Fact]
    public void MetadataAndOtherActions_GiveTheirReasons()
    {
        var downloading = TorrentActionAvailability.For(Snapshot(ContractTorrentState.Downloading), false);
        Assert.Equal("Only a paused torrent or one in error can be resumed.", downloading.Resume.UnavailableReason);
        Assert.Equal(
            "Only a torrent that is resolving metadata can refresh its metadata.",
            downloading.RefreshMetadata.UnavailableReason
        );
        Assert.False(downloading.ResetMetadataSession.Allowed);
        Assert.Equal(
            "Only a torrent that is resolving metadata can reset its metadata session.",
            downloading.ResetMetadataSession.UnavailableReason
        );
        Assert.Equal(
            "Only a failed or timed-out completion callback can be retried.",
            downloading.RetryCompletionCallback.UnavailableReason
        );
        Assert.True(downloading.Remove.Allowed);

        var resolving = TorrentActionAvailability.For(Snapshot(ContractTorrentState.ResolvingMetadata), false);
        Assert.True(resolving.RefreshMetadata.Allowed);
        Assert.True(resolving.ResetMetadataSession.Allowed);

        var failedCallback = Snapshot(ContractTorrentState.Completed);
        failedCallback.CompletionCallbackState = TorrentCompletionCallbackState.Failed;
        Assert.True(TorrentActionAvailability.For(failedCallback, false).RetryCompletionCallback.Allowed);

        var removed = TorrentActionAvailability.For(Snapshot(ContractTorrentState.Removed), false);
        Assert.Equal("This torrent is already removed.", removed.Remove.UnavailableReason);
    }

    [Fact]
    public void AutomaticMetadataReset_TurnsOffPauseResumeRefreshResetAndRemove()
    {
        const string resetRunning = "An automatic metadata reset is already running.";
        var resolving = TorrentActionAvailability.For(Snapshot(ContractTorrentState.ResolvingMetadata), true);

        Assert.Equal(resetRunning, resolving.Pause.UnavailableReason);
        Assert.Equal(resetRunning, resolving.RefreshMetadata.UnavailableReason);
        Assert.Equal(resetRunning, resolving.ResetMetadataSession.UnavailableReason);
        Assert.False(resolving.Remove.Allowed);
        Assert.Equal(resetRunning, resolving.Remove.UnavailableReason);
        // A state that does not allow the action keeps its own reason.
        Assert.Equal("Only a paused torrent or one in error can be resumed.", resolving.Resume.UnavailableReason);

        var error = TorrentActionAvailability.For(Snapshot(ContractTorrentState.Error), true);
        Assert.Equal(resetRunning, error.Resume.UnavailableReason);
    }

    [Fact]
    public void Refusals_GiveTheSameReasonAsTheFlag()
    {
        var seeding = Snapshot(ContractTorrentState.Seeding);
        Assert.Equal(TorrentActionAvailability.PauseReason, TorrentActionAvailability.RefusalReason(seeding, "pause"));
        Assert.Equal(TorrentActionAvailability.ResumeReason, TorrentActionAvailability.RefusalReason(seeding, "resume"));
        Assert.Equal(
            TorrentActionAvailability.RefreshMetadataReason,
            TorrentActionAvailability.RefusalReason(seeding, "refresh_metadata"));
        Assert.Equal(
            TorrentActionAvailability.ResetMetadataSessionReason,
            TorrentActionAvailability.RefusalReason(seeding, "reset_metadata_session"));
        Assert.Equal(
            TorrentActionAvailability.RetryCompletionCallbackReason,
            TorrentActionAvailability.RefusalReason(seeding, "retry_completion_callback"));
        Assert.Equal(TorrentActionAvailability.ResumeNextReason, TorrentActionAvailability.RefusalReason(seeding, "resume_next"));
        Assert.Equal(
            TorrentActionAvailability.ResumeOnHoldReason,
            TorrentActionAvailability.RefusalReason(seeding, "resume_on_hold"));

        var next = Snapshot(ContractTorrentState.Queued);
        next.PriorityQueueOrder = 1;
        Assert.Equal(TorrentActionAvailability.AlreadyNextReason, TorrentActionAvailability.RefusalReason(next, "make_next"));

        var held = Snapshot(ContractTorrentState.Queued);
        held.IsQueueHeld = true;
        Assert.Equal(TorrentActionAvailability.AlreadyOnHoldReason, TorrentActionAvailability.RefusalReason(held, "hold"));

        // The torrent changed between the check and the change: the action's state reason.
        var queued = Snapshot(ContractTorrentState.Queued);
        Assert.Equal(TorrentActionAvailability.HoldReason, TorrentActionAvailability.RefusalReason(queued, "hold"));
        Assert.Equal(
            TorrentActionAvailability.ReleaseHoldReason,
            TorrentActionAvailability.RefusalReason(Snapshot(ContractTorrentState.Downloading), "release_hold"));

        Assert.Throws<ArgumentOutOfRangeException>(() => TorrentActionAvailability.RefusalReason(queued, "unknown"));
    }

    [Theory]
    [InlineData("PendingFinalization", "Waiting For Final Payload")]
    [InlineData("WaitingForFeedback", "Waiting For TVMaze")]
    [InlineData("Invoked", "Final Feedback Received")]
    [InlineData("Failed", "Callback Failed")]
    [InlineData("TimedOut", "Callback Timed Out")]
    [InlineData("FutureState", "FutureState")]
    [InlineData(null, null)]
    [InlineData(" ", null)]
    public void CompletionCallbackStates_HaveTheAgreedLabels(string? state, string? label)
    {
        Assert.Equal(label, CompletionCallbackStateLabels.For(state));
    }

    [Fact]
    public void CompletionCallbackLabels_CoverEveryState()
    {
        foreach (var state in Enum.GetValues<TorrentCompletionCallbackState>())
        {
            Assert.NotEqual(state.ToString(), CompletionCallbackStateLabels.For(state));
        }
    }

    [Fact]
    public void VpnWording_CoversEveryReasonAndAlwaysGivesAProcessingMessage()
    {
        Assert.Equal(
            [
                "The service is using the configured direct ISP connection.",
                "The VPN check returned an invalid public address.",
                "The VPN check timed out.",
                "The VPN check service could not be reached.",
                "The VPN check failed unexpectedly.",
                "The VPN is available, but torrent processing could not restart.",
                "Torrent processing could not be paused cleanly.",
            ],
            Enum.GetValues<VpnConnectionReason>().Select(reason => VpnOperatorWording.ReasonMessage(reason))
        );
        Assert.Null(VpnOperatorWording.ReasonMessage(null));

        Assert.Equal(
            "VPN connection is available. Torrent processing is active.",
            VpnOperatorWording.TorrentProcessingMessage(true, null)
        );
        Assert.Equal(
            "VPN validation is disabled. Torrent processing is active.",
            VpnOperatorWording.TorrentProcessingMessage(false, " ")
        );
        Assert.Equal(
            "VPN connection could not be confirmed. Torrent processing is paused.",
            VpnOperatorWording.TorrentProcessingMessage(
                true, "VPN connection could not be confirmed. Torrent processing is paused.")
        );
    }

    private static IEnumerable<(string Value, string Label)> Pairs(IEnumerable<AllowedValueChoiceDto> choices)
    {
        return choices.Select(choice => (choice.Value, choice.Label));
    }

    private static TorrentSnapshot Snapshot(ContractTorrentState state)
    {
        return new TorrentSnapshot
        {
            TorrentId = Guid.NewGuid(),
            Name = "Example",
            State = state,
            DesiredState = TorrentDesiredState.Runnable,
            MagnetUri = "magnet:?xt=urn:btih:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&dn=Example",
            InfoHash = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
            DownloadRootPath = "/tmp",
            SavePath = "/tmp/Example",
            ProgressPercent = 10,
            DownloadedBytes = 10,
            UploadedBytes = 0,
            TotalBytes = 100,
            DownloadRateBytesPerSecond = 0,
            UploadRateBytesPerSecond = 0,
            TrackerCount = 1,
            ConnectedPeerCount = 0,
            AddedAtUtc = DateTimeOffset.UtcNow.AddMinutes(-10),
            LastActivityAtUtc = DateTimeOffset.UtcNow,
        };
    }
}
