using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd.PatchPanelTests;

[Collection("Process-wide static state")]
public class PatchPanelWorkflowTests(TempYamlCliFixture fs, ITestOutputHelper outputHelper)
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
    public async Task patchpanel_cli_workflow_test() {
        // Add
        (var output, var yaml) = await ExecuteAsync("patchpanel", "add", "patch-panel-01");
        Assert.Equal("Patch panel 'patch-panel-01' added.\n", output);
        Assert.Contains("kind: PatchPanel", yaml);

        // Update
        (output, yaml) = await ExecuteAsync(
            "patchpanel", "set", "patch-panel-01",
            "--model", "Generic 24-Port Cat6"
        );
        Assert.Equal("Patch panel 'patch-panel-01' updated.\n", output);
        Assert.Contains("model: Generic 24-Port Cat6", yaml);

        // Add a port
        (output, yaml) = await ExecuteAsync(
            "patchpanel", "port", "add", "patch-panel-01",
            "--type", "rj45",
            "--speed", "1",
            "--count", "24"
        );
        Assert.Equal("Port added to patch panel 'patch-panel-01'.\n", output);
        Assert.Contains("type: rj45", yaml);

        // Describe
        (output, _) = await ExecuteAsync("patchpanel", "describe", "patch-panel-01");
        Assert.Contains("patch-panel-01", output);
        Assert.Contains("rj45", output);

        // Delete
        (output, yaml) = await ExecuteAsync("patchpanel", "del", "patch-panel-01");
        Assert.Equal("Patch panel 'patch-panel-01' deleted.\n", output);
        Assert.DoesNotContain("patch-panel-01", yaml);
    }
}
