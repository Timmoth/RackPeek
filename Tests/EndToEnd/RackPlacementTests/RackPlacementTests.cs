using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd.RackPlacementTests;

[Collection("Process-wide static state")]
public class RackPlacementTests(TempYamlCliFixture fs, ITestOutputHelper outputHelper)
    : IClassFixture<TempYamlCliFixture> {
    private async Task<(string, string)> ExecuteAsync(params string[] args) {
        outputHelper.WriteLine($"rpk {string.Join(" ", args)}");

        var output = await YamlCliTestHost.RunAsync(
            args,
            fs.Root,
            outputHelper,
            "config.yaml");

        outputHelper.WriteLine(output);

        var yaml = await File.ReadAllTextAsync(Path.Combine(fs.Root, "config.yaml"));
        return (output, yaml);
    }

    [Fact]
    public async Task placing_a_resource_in_a_rack_sets_and_clears_rackPlacement() {
        await ExecuteAsync("rack", "add", "lab-rack-01");
        await ExecuteAsync("rack", "set", "lab-rack-01", "--total-u", "12");
        await ExecuteAsync("other", "add", "kvm-bridge-01");

        (var output, var yaml) = await ExecuteAsync(
            "rackplacement", "set", "kvm-bridge-01",
            "--rack", "lab-rack-01",
            "--start-u", "8",
            "--u-height", "1"
        );
        Assert.Contains("placed in rack 'lab-rack-01'", output);
        Assert.Contains("rack: lab-rack-01", yaml);
        Assert.Contains("startU: 8", yaml);

        (output, yaml) = await ExecuteAsync("rackplacement", "clear", "kvm-bridge-01");
        Assert.Contains("removed from its rack", output);
        Assert.DoesNotContain("rackPlacement", yaml);
    }

    [Fact]
    public async Task placement_exceeding_the_racks_total_u_is_rejected() {
        await ExecuteAsync("rack", "add", "small-rack-01");
        await ExecuteAsync("rack", "set", "small-rack-01", "--total-u", "4");
        await ExecuteAsync("other", "add", "oversized-device-01");

        (var output, var yaml) = await ExecuteAsync(
            "rackplacement", "set", "oversized-device-01",
            "--rack", "small-rack-01",
            "--start-u", "3",
            "--u-height", "4"
        );

        Assert.Contains("does not fit", output, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("rackPlacement", yaml);
    }

    [Fact]
    public async Task several_resources_can_share_the_same_rack_slot() {
        await ExecuteAsync("rack", "add", "shared-rack-01");
        await ExecuteAsync("other", "add", "kvm-bridge-02");
        await ExecuteAsync("other", "add", "rf-bridge-02");
        await ExecuteAsync("other", "add", "smarthub-bridge-02");

        foreach (var device in new[] { "kvm-bridge-02", "rf-bridge-02", "smarthub-bridge-02" }) {
            (var output, _) = await ExecuteAsync(
                "rackplacement", "set", device,
                "--rack", "shared-rack-01",
                "--start-u", "8",
                "--u-height", "1"
            );
            Assert.Contains("placed in rack 'shared-rack-01'", output);
        }

        (var describeOutput, _) = await ExecuteAsync("rack", "describe", "shared-rack-01");
        Assert.Contains("kvm-bridge-02", describeOutput);
        Assert.Contains("rf-bridge-02", describeOutput);
        Assert.Contains("smarthub-bridge-02", describeOutput);
    }
}
