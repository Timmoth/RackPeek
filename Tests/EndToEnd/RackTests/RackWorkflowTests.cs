using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.EndToEnd.RackTests;

[Collection("Process-wide static state")]
public class RackWorkflowTests(TempYamlCliFixture fs, ITestOutputHelper outputHelper)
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
    public async Task rack_cli_workflow_test() {
        // Add a rack
        (var output, var yaml) = await ExecuteAsync("rack", "add", "lab-rack-01");
        Assert.Equal("Rack 'lab-rack-01' added.\n", output);
        Assert.Contains("kind: Rack", yaml);
        Assert.Contains("name: lab-rack-01", yaml);

        // Update it
        (output, yaml) = await ExecuteAsync(
            "rack", "set", "lab-rack-01",
            "--total-u", "24",
            "--location", "Garage"
        );
        Assert.Equal("Rack 'lab-rack-01' updated.\n", output);
        Assert.Contains("totalU: 24", yaml);
        Assert.Contains("location: Garage", yaml);

        // Get by name
        (output, _) = await ExecuteAsync("rack", "get", "lab-rack-01");
        Assert.Contains("lab-rack-01", output);
        Assert.Contains("24", output);
        Assert.Contains("Garage", output);

        // Describe
        (output, _) = await ExecuteAsync("rack", "describe", "lab-rack-01");
        Assert.Contains("lab-rack-01", output);
        Assert.Contains("None", output); // no occupants yet

        // Delete
        (output, yaml) = await ExecuteAsync("rack", "del", "lab-rack-01");
        Assert.Equal("Rack 'lab-rack-01' deleted.\n", output);
        Assert.DoesNotContain("lab-rack-01", yaml);
    }
}
