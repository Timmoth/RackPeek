using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd.AccessPointTests;

[Collection("Process-wide static state")]
public class AccessPointAliasTests(TempYamlCliFixture fs, ITestOutputHelper outputHelper)
    : IClassFixture<TempYamlCliFixture> {
    private async Task<(string Output, int ExitCode, string Yaml)> ExecuteAsync(params string[] args) {
        var exitCode = 0;
        var output = await YamlCliTestHost.RunAsync(args, fs.Root, outputHelper, "config.yaml", code => exitCode = code);
        return (output, exitCode, await File.ReadAllTextAsync(Path.Combine(fs.Root, "config.yaml")));
    }

    [Fact]
    public async Task ap_is_a_short_name_for_accesspoints() {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");

        (var added, var addExit, var yaml) = await ExecuteAsync("ap", "add", "ap01");
        await ExecuteAsync("ap", "set", "ap01", "--model", "U6-Lite");

        Assert.Equal(0, addExit);
        Assert.Equal("Access Point 'ap01' added.\n", added);
        Assert.Contains("kind: AccessPoint", yaml);
        Assert.Equal(
            (await ExecuteAsync("accesspoints", "describe", "ap01")).Output,
            (await ExecuteAsync("ap", "describe", "ap01")).Output);
    }
}
