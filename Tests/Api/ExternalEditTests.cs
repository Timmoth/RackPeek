using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Helpers;
using RackPeek.Domain.Persistence;
using RackPeek.Domain.Resources.SystemResources;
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
    public async Task Repeated_writes_refuse_a_damaged_external_edit_until_repaired() {
        const string valid = "version: 5\nresources:\n- kind: System\n  name: alpha\n";
        await File.WriteAllTextAsync(ConfigPath, valid);
        using IServiceScope scope = Factory.Services.CreateScope();
        IResourceCollection repo = scope.ServiceProvider.GetRequiredService<IResourceCollection>();
        const string damaged = "version: 5\nresources: [";
        await File.WriteAllTextAsync(ConfigPath, damaged);

        for (var i = 0; i < 2; i++) {
            await Assert.ThrowsAsync<ConfigLoadException>(() => repo.AddAsync(new SystemResource { Name = "beta" }));
            Assert.Equal(damaged, await File.ReadAllTextAsync(ConfigPath));
        }

        await File.WriteAllTextAsync(ConfigPath, valid);
        await repo.AddAsync(new SystemResource { Name = "beta" });
        Assert.True(await repo.Exists("alpha"));
        Assert.True(await repo.Exists("beta"));
    }

    [Fact]
    public async Task Updating_a_stale_resource_cannot_undo_an_external_change() {
        await File.WriteAllTextAsync(ConfigPath, "version: 5\nresources:\n- kind: System\n  name: alpha\n");
        using IServiceScope scope = Factory.Services.CreateScope();
        IResourceCollection repo = scope.ServiceProvider.GetRequiredService<IResourceCollection>();
        SystemResource system = Assert.IsType<SystemResource>(await repo.GetByNameAsync("alpha"));
        const string edited = "version: 5\nresources:\n- kind: System\n  name: alpha\n  os: debian\n";
        await File.WriteAllTextAsync(ConfigPath, edited);
        system.Ip = "10.0.0.5";

        await Assert.ThrowsAsync<ConflictException>(() => repo.UpdateAsync(system));
        Assert.Equal(edited, await File.ReadAllTextAsync(ConfigPath));
        Assert.Equal("debian", (await repo.GetByNameAsync<SystemResource>("alpha"))?.Os);
    }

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
