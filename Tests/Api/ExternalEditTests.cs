using System.Net;
using System.Net.Http.Json;
using Tests.EndToEnd.Infra;
using Xunit.Abstractions;

namespace Tests.Api;

/// <summary>
///     The container ships the CLI next to the server, and both edit the same
///     config.yaml. The server keeps the inventory in memory, so a change made by the
///     CLI while it runs must not be overwritten by the server's next save (#357).
/// </summary>
[Collection("Yaml CLI tests")]
public class ExternalEditTests(ITestOutputHelper output) : ApiTestBase(output) {
    private string ConfigPath => Path.Combine(TempDir, "config.yaml");

    [Fact]
    public async Task A_resource_deleted_with_the_cli_stays_deleted_after_the_server_saves() {
        await File.WriteAllTextAsync(ConfigPath, """
            version: 3
            resources:
            - kind: System
              name: alpha
            - kind: System
              name: beta
            """);

        HttpClient client = CreateClient(true);
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/api/inventory")).StatusCode);

        var cli = await YamlCliTestHost.RunAsync(["systems", "del", "alpha"], TempDir, Output, "config.yaml");
        Assert.Contains("deleted", cli);

        HttpResponseMessage merge = await client.PostAsJsonAsync(
            "/api/inventory",
            new { yaml = "version: 3\nresources:\n- kind: System\n  name: gamma\n", mode = "Merge" });
        Assert.Equal(HttpStatusCode.OK, merge.StatusCode);

        var yaml = await File.ReadAllTextAsync(ConfigPath);
        Assert.DoesNotContain("name: alpha", yaml);
        Assert.Contains("name: beta", yaml);
        Assert.Contains("name: gamma", yaml);
    }

    [Fact]
    public async Task A_resource_added_with_the_cli_survives_a_server_save_and_is_served() {
        await File.WriteAllTextAsync(ConfigPath, """
            version: 3
            resources:
            - kind: System
              name: alpha
            """);

        HttpClient client = CreateClient(true);
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/api/inventory")).StatusCode);

        await YamlCliTestHost.RunAsync(["systems", "add", "from-cli"], TempDir, Output, "config.yaml");

        HttpResponseMessage merge = await client.PostAsJsonAsync(
            "/api/inventory",
            new { yaml = "version: 3\nresources:\n- kind: System\n  name: from-api\n", mode = "Merge" });
        Assert.Equal(HttpStatusCode.OK, merge.StatusCode);

        var served = await client.GetStringAsync("/api/inventory");
        Assert.Contains("from-cli", served);
        Assert.Contains("from-api", served);
        Assert.Contains("name: from-cli", await File.ReadAllTextAsync(ConfigPath));
    }
}
