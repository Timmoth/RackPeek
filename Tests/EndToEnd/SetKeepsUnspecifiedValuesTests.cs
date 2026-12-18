using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd;

/// <summary>
///     <c>set</c> changes only what it is given. Its boolean and numeric options used to
///     reach the update as false and 0 when left out, so <c>servers set srv01 --ram 32</c>
///     switched IPMI off and <c>servers set srv01 --ipmi</c> cleared the RAM.
/// </summary>
[Collection("Process-wide static state")]
public class SetKeepsUnspecifiedValuesTests(TempYamlCliFixture fs, ITestOutputHelper outputHelper)
    : IClassFixture<TempYamlCliFixture> {
    private async Task<string> ExecuteAsync(params string[] args) {
        outputHelper.WriteLine($"rpk {string.Join(" ", args)}");
        var output = await YamlCliTestHost.RunAsync(args, fs.Root, outputHelper, "config.yaml");
        outputHelper.WriteLine(output);
        return await File.ReadAllTextAsync(Path.Combine(fs.Root, "config.yaml"));
    }

    private async Task StartWithAsync(params string[][] commands) {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");
        foreach (var command in commands)
            await ExecuteAsync(command);
    }

    [Fact]
    public async Task Setting_ram_keeps_ipmi() {
        await StartWithAsync(["servers", "add", "srv01"], ["servers", "set", "srv01", "--ipmi"]);

        var yaml = await ExecuteAsync("servers", "set", "srv01", "--ram", "32");

        Assert.Contains("ipmi: true", yaml);
        Assert.Contains("size: 32", yaml);
    }

    [Fact]
    public async Task Setting_ipmi_keeps_ram() {
        await StartWithAsync(["servers", "add", "srv01"], ["servers", "set", "srv01", "--ram", "32", "--ram_mts", "3200"]);

        var yaml = await ExecuteAsync("servers", "set", "srv01", "--ipmi");

        Assert.Contains("ipmi: true", yaml);
        Assert.Contains("size: 32", yaml);
        Assert.Contains("mts: 3200", yaml);
    }

    [Fact]
    public async Task Ipmi_can_still_be_switched_off() {
        await StartWithAsync(["servers", "add", "srv01"], ["servers", "set", "srv01", "--ipmi"]);

        var yaml = await ExecuteAsync("servers", "set", "srv01", "--ipmi", "false");

        Assert.Contains("ipmi: false", yaml);
    }

    [Theory]
    [InlineData("switches")]
    [InlineData("routers")]
    [InlineData("firewalls")]
    public async Task Setting_the_model_keeps_managed_and_poe(string kind) {
        await StartWithAsync([kind, "add", "dev01"], [kind, "set", "dev01", "--managed", "--poe"]);

        var yaml = await ExecuteAsync(kind, "set", "dev01", "--model", "Model-X");

        Assert.Contains("managed: true", yaml);
        Assert.Contains("poe: true", yaml);
        Assert.Contains("model: Model-X", yaml);
    }
}
