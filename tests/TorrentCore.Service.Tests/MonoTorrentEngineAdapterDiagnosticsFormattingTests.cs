using TorrentCore.Core.Diagnostics;
using TorrentCore.Service.Engine;

namespace TorrentCore.Service.Tests;

public sealed class MonoTorrentEngineAdapterDiagnosticsFormattingTests
{
    [Theory]
    [InlineData("ipv4://107.182.123.177:42144/", "107.182.123.177:42144")]
    [InlineData("ipv6://[2001:db8::1]:51413/", "[2001:db8::1]:51413")]
    public void FormatPeerEndpoint_SendsAddressAndPortOnly(string engineUri, string expected)
    {
        Assert.Equal(expected, MonoTorrentEngineAdapter.FormatPeerEndpoint(new Uri(engineUri)));
    }

    [Theory]
    [InlineData("udp://tracker.example.org:1337/announce", "tracker.example.org:1337")]
    [InlineData("https://tracker.example.org/announce", "tracker.example.org")]
    [InlineData("https://tracker.example.org:8443/announce", "tracker.example.org:8443")]
    [InlineData("http://private.example.net:2710/a1b2c3d4e5f6/announce?passkey=secret", "private.example.net:2710")]
    [InlineData("https://user:secret@tracker.example.org/announce", "tracker.example.org")]
    [InlineData("udp://[2001:db8::2]:6969/announce", "[2001:db8::2]:6969")]
    public void FormatTrackerAddress_SendsHostAndPortButNeverPathQueryOrUserInformation(
        string trackerUri,
        string expected)
    {
        var address = MonoTorrentEngineAdapter.FormatTrackerAddress(new Uri(trackerUri));

        Assert.Equal(expected, address);
        Assert.DoesNotContain("secret", address, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("announce", address, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void FormatTrackerAddress_SendsNoValueWithoutAnAbsoluteAddress()
    {
        Assert.Null(MonoTorrentEngineAdapter.FormatTrackerAddress(null));
        Assert.Null(MonoTorrentEngineAdapter.FormatTrackerAddress(new Uri("announce", UriKind.Relative)));
    }

    [Fact]
    public void SecondsSinceOrNever_SendsNoValueForNeverAndWholeSecondsOtherwise()
    {
        Assert.Null(MonoTorrentEngineAdapter.SecondsSinceOrNever(TimeSpan.MaxValue));
        Assert.Equal(0, MonoTorrentEngineAdapter.SecondsSinceOrNever(TimeSpan.Zero));
        Assert.Equal(0, MonoTorrentEngineAdapter.SecondsSinceOrNever(TimeSpan.FromSeconds(-5)));
        Assert.Equal(94_512, MonoTorrentEngineAdapter.SecondsSinceOrNever(TimeSpan.FromSeconds(94_512.9)));
    }

    [Fact]
    public void CreateConnectionActivitySummaryLogRequest_SetsTheTorrentId()
    {
        var torrentId = Guid.NewGuid();
        var serviceInstanceId = Guid.NewGuid();
        var windowStartedAtUtc = new DateTimeOffset(2026, 12, 6, 10, 0, 0, TimeSpan.Zero);
        var summary = new ConnectionActivitySummary(
            torrentId,
            windowStartedAtUtc,
            windowStartedAtUtc.AddMinutes(1),
            PeersFoundEvents: 2,
            NewPeersFound: 5,
            PeerConnectedEvents: 3,
            PeerDisconnectedEvents: 1,
            ConnectionFailureEvents: 4,
            ConnectionFailuresByReason: new Dictionary<string, int> { ["Unreachable"] = 4 }
        );

        var request = MonoTorrentEngineAdapter.CreateConnectionActivitySummaryLogRequest(
            summary,
            "Example Torrent",
            serviceInstanceId
        );

        Assert.Equal(torrentId, request.TorrentId);
        Assert.Equal(serviceInstanceId, request.ServiceInstanceId);
        Assert.Equal(ActivityLogLevel.Information, request.Level);
        Assert.Equal("runtime", request.Category);
        Assert.Equal("runtime.connection.activity_summary", request.EventType);
        Assert.Equal("Connection activity summary for torrent 'Example Torrent'.", request.Message);
        Assert.Contains(torrentId.ToString(), request.DetailsJson);
    }
}
