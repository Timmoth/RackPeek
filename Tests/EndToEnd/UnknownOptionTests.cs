using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd;

/// <summary>
///     A mistyped option used to be dropped silently: <c>servers set srv01 --rma 32</c>
///     reported success, exited 0 and changed nothing. It must fail and say which option.
/// </summary>
[Collection("Process-wide static state")]
public class UnknownOptionTests(TempYamlCliFixture fs, ITestOutputHelper outputHelper)
    : IClassFixture<TempYamlCliFixture> {
    private async Task<(string Output, int ExitCode, string Yaml)> ExecuteAsync(params string[] args) {
        outputHelper.WriteLine($"rpk {string.Join(" ", args)}");

        var exitCode = 0;
        var output = await YamlCliTestHost.RunAsync(args, fs.Root, outputHelper, "config.yaml", code => exitCode = code);
        outputHelper.WriteLine(output);

        return (output, exitCode, await File.ReadAllTextAsync(Path.Combine(fs.Root, "config.yaml")));
    }

    [Fact]
    public async Task A_mistyped_option_fails_and_changes_nothing() {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");
        await ExecuteAsync("servers", "add", "srv01");
        (_, _, var before) = await ExecuteAsync("servers", "get", "srv01");

        (var output, var exitCode, var after) = await ExecuteAsync("servers", "set", "srv01", "--rma", "32");

        Assert.NotEqual(0, exitCode);
        Assert.Contains("rma", output);
        Assert.DoesNotContain("updated", output);
        Assert.Equal(before, after);
    }

    [Fact]
    public async Task An_unknown_option_on_add_creates_nothing() {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");

        (var output, var exitCode, var yaml) = await ExecuteAsync("servers", "add", "srv02", "--bogus", "yes");

        Assert.NotEqual(0, exitCode);
        Assert.Contains("bogus", output);
        Assert.DoesNotContain("srv02", yaml);
    }

    [Theory]
    [InlineData("switches", "--model")]
    [InlineData("routers", "--model")]
    [InlineData("firewalls", "--model")]
    [InlineData("switches", "--Model")]
    public async Task Set_model_is_saved_in_either_spelling(string kind, string option) {
        await File.WriteAllTextAsync(Path.Combine(fs.Root, "config.yaml"), "");
        await ExecuteAsync(kind, "add", "dev01");

        (_, var exitCode, var yaml) = await ExecuteAsync(kind, "set", "dev01", option, "Model-X");

        Assert.Equal(0, exitCode);
        Assert.Contains("model: Model-X", yaml);
    }
}
