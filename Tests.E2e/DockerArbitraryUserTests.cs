using System.Net;
using DotNet.Testcontainers.Builders;
using DotNet.Testcontainers.Containers;
using Xunit.Abstractions;

namespace Tests.E2e;

/// <summary>
///     Compose files commonly pin <c>user: "1000:100"</c> so files written to a host
///     bind mount belong to the person who owns the directory (#351). The image has to
///     work for a user and group it has never heard of, not only for its own app user.
/// </summary>
public class DockerArbitraryUserTests(ITestOutputHelper output) : IDisposable {
    private const string _dockerImage = "rackpeek:ci";

    private readonly string _configDir = CreateWorldWritableDirectory();

    [Fact]
    public async Task Web_ui_serves_pages_when_the_container_runs_as_an_arbitrary_user_on_a_host_directory() {
        await using IContainer container = new ContainerBuilder(_dockerImage)
            .WithCreateParameterModifier(p => p.User = "1000:100")
            .WithBindMount(_configDir, "/app/config")
            .WithPortBinding(8080, true)
            .WithWaitStrategy(
                Wait.ForUnixContainer()
                    .UntilHttpRequestIsSucceeded(r => r.ForPort(8080).ForPath("/health")))
            .Build();

        await container.StartAsync();

        using var http = new HttpClient();
        HttpResponseMessage response =
            await http.GetAsync(new Uri($"http://127.0.0.1:{container.GetMappedPublicPort(8080)}/"));

        if (response.StatusCode != HttpStatusCode.OK) {
            (string stdout, string stderr) logs = await container.GetLogsAsync();
            output.WriteLine(logs.stdout);
            output.WriteLine(logs.stderr);
        }

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    public void Dispose() {
        GC.SuppressFinalize(this);

        try {
            Directory.Delete(_configDir, true);
        }
        catch (IOException) {
            // Files written by uid 1000 inside the container may not be removable here;
            // the OS temp cleaner will collect them.
        }
        catch (UnauthorizedAccessException) {
        }
    }

    private static string CreateWorldWritableDirectory() {
        var dir = Path.Combine(Path.GetTempPath(), $"rpk-user-{Guid.NewGuid():N}");
        Directory.CreateDirectory(dir);

        // Stands in for a host directory owned by uid 1000.
        if (!OperatingSystem.IsWindows())
            File.SetUnixFileMode(dir, (UnixFileMode)0b111_111_111);
        return dir;
    }
}
