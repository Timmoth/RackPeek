using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd.SystemTests;

[Collection("Process-wide static state")]
public class SystemIpOutputTests(TempYamlCliFixture fs, ITestOutputHelper outputHelper)
    : IClassFixture<TempYamlCliFixture> {
    private async Task<string> ExecuteAsync(params string[] args) =>
        await YamlCliTestHost.RunAsync(args, fs.Root, outputHelper, "config.yaml");

    private async Task GivenSystemWithIp() {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");
        await ExecuteAsync("systems", "add", "sys01");
        await ExecuteAsync("systems", "set", "sys01", "--ip", "10.0.20.10");
    }

    [Theory]
    [InlineData("describe", "sys01")]
    [InlineData("get", "sys01")]
    [InlineData("list")]
    [InlineData("summary")]
    public async Task system_output_shows_its_ip(params string[] verbAndArgs) {
        await GivenSystemWithIp();

        var output = await ExecuteAsync(["systems", .. verbAndArgs]);

        Assert.Contains("10.0.20.10", output);
    }

    [Fact]
    public async Task get_shows_ip_in_one_line_summary() {
        await GivenSystemWithIp();

        var output = await ExecuteAsync("systems", "get", "sys01");

        Assert.Contains("OS: Unknown, IP: 10.0.20.10, Cores:", output);
    }
}
