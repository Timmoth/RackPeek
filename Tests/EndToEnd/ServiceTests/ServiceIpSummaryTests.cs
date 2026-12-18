using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd.ServiceTests;

[Collection("Process-wide static state")]
public class ServiceIpSummaryTests(TempYamlCliFixture fs, ITestOutputHelper outputHelper)
    : IClassFixture<TempYamlCliFixture> {
    private async Task<string> ExecuteAsync(params string[] args) =>
        await YamlCliTestHost.RunAsync(args, fs.Root, outputHelper, "config.yaml");

    [Fact]
    public async Task summary_counts_ips_services_inherit_from_their_system() {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");
        await ExecuteAsync("systems", "add", "vm-media");
        await ExecuteAsync("systems", "set", "vm-media", "--ip", "192.168.0.20");
        await ExecuteAsync("services", "add", "plex");
        await ExecuteAsync("services", "set", "plex", "--runs-on", "vm-media", "--port", "32400");
        await ExecuteAsync("services", "add", "jellyfin");
        await ExecuteAsync("services", "set", "jellyfin", "--runs-on", "vm-media", "--port", "8096");
        await ExecuteAsync("services", "add", "dns");
        await ExecuteAsync("services", "set", "dns", "--ip", "192.168.0.53");
        await ExecuteAsync("services", "add", "unplaced");

        var output = await ExecuteAsync("summary");

        Assert.Contains("IP Addresses: 2", output);
    }
}
