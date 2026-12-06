namespace TorrentCore.Service.Vpn;

/// <summary>
/// Operator wording for the VPN connection (UI-001 A-03). The sentences are the ones the operator UIs showed before
/// (agreed 2026-12-06); the Service now sends them so the UIs keep no copies.
/// </summary>
internal static class VpnOperatorWording
{
    public const string Available = "VPN connection is available. Torrent processing is active.";
    public const string ValidationDisabled = "VPN validation is disabled. Torrent processing is active.";

    /// <summary>The processing message the Service sends: the coordinator's message, or the Ready or Disabled one.</summary>
    public static string TorrentProcessingMessage(bool validationEnabled, string? operatorMessage)
    {
        return string.IsNullOrWhiteSpace(operatorMessage)
            ? validationEnabled ? Available : ValidationDisabled
            : operatorMessage;
    }

    public static string? ReasonMessage(VpnConnectionReason? reason)
    {
        return reason switch
        {
            VpnConnectionReason.DirectIsp              => "The service is using the configured direct ISP connection.",
            VpnConnectionReason.InvalidResponse        => "The VPN check returned an invalid public address.",
            VpnConnectionReason.TimedOut               => "The VPN check timed out.",
            VpnConnectionReason.EndpointFailure        => "The VPN check service could not be reached.",
            VpnConnectionReason.UnexpectedFailure      => "The VPN check failed unexpectedly.",
            VpnConnectionReason.EngineActivationFailed => "The VPN is available, but torrent processing could not restart.",
            VpnConnectionReason.EngineSuspensionFailed => "Torrent processing could not be paused cleanly.",
            null                                        => null,
            _ => throw new ArgumentOutOfRangeException(nameof(reason), reason, "VPN reason has no operator wording."),
        };
    }
}
