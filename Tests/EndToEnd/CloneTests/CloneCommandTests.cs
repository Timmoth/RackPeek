using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd.CloneTests;

[Collection("Process-wide static state")]
public class CloneCommandTests(TempYamlCliFixture fs, ITestOutputHelper outputHelper)
    : IClassFixture<TempYamlCliFixture> {
    private async Task<(string Output, int ExitCode, string Yaml)> ExecuteAsync(params string[] args) {
        outputHelper.WriteLine($"rpk {string.Join(" ", args)}");

        var exitCode = 0;
        var output = await YamlCliTestHost.RunAsync(args, fs.Root, outputHelper, "config.yaml", code => exitCode = code);
        outputHelper.WriteLine(output);

        return (output, exitCode, await File.ReadAllTextAsync(Path.Combine(fs.Root, "config.yaml")));
    }

    [Theory]
    [InlineData("servers", "Server")]
    [InlineData("switches", "Switch")]
    [InlineData("routers", "Router")]
    [InlineData("firewalls", "Firewall")]
    [InlineData("accesspoints", "Accesspoint")]
    [InlineData("ups", "Ups")]
    [InlineData("desktops", "Desktop")]
    [InlineData("laptops", "Laptop")]
    [InlineData("other", "Other")]
    [InlineData("systems", "System")]
    [InlineData("services", "Service")]
    public async Task Clone_adds_a_copy_under_the_new_name(string command, string kind) {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");
        await ExecuteAsync(command, "add", "orig01");

        (var output, var exitCode, var yaml) = await ExecuteAsync(command, "clone", "orig01", "copy01");

        Assert.Equal(0, exitCode);
        Assert.Equal($"{kind} 'orig01' cloned to 'copy01'.\n", output);
        Assert.Contains("name: orig01", yaml);
        Assert.Contains("name: copy01", yaml);
    }

    [Fact]
    public async Task Clone_copies_the_original_details() {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");
        await ExecuteAsync("servers", "add", "pve01");
        await ExecuteAsync("systems", "add", "vm01");
        await ExecuteAsync("systems", "set", "vm01", "--os", "debian-12", "--ip", "10.0.0.5", "--runs-on", "pve01");

        (_, _, var yaml) = await ExecuteAsync("systems", "clone", "vm01", "vm02");

        Assert.Contains("""
                        - kind: System
                          os: debian-12
                          ip: 10.0.0.5
                          name: vm02
                          runsOn:
                          - pve01
                        """, yaml);
    }

    [Fact]
    public async Task Clone_to_a_name_in_use_fails_and_changes_nothing() {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");
        await ExecuteAsync("servers", "add", "srv01");
        (_, _, var before) = await ExecuteAsync("switches", "add", "sw01");

        (var output, var exitCode, var after) = await ExecuteAsync("servers", "clone", "srv01", "sw01");

        Assert.NotEqual(0, exitCode);
        Assert.Contains("already exists", output, StringComparison.OrdinalIgnoreCase);
        Assert.Equal(before, after);
    }

    [Fact]
    public async Task Clone_of_an_unknown_resource_fails() {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");
        (_, _, var before) = await ExecuteAsync("switches", "add", "sw01");

        (var output, var exitCode, var after) = await ExecuteAsync("servers", "clone", "sw01", "srv02");

        Assert.NotEqual(0, exitCode);
        Assert.Contains("not found", output, StringComparison.OrdinalIgnoreCase);
        Assert.Equal(before, after);
    }
}
