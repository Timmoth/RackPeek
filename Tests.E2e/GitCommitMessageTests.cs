using System.Diagnostics;
using DotNet.Testcontainers.Builders;
using DotNet.Testcontainers.Containers;
using LibGit2Sharp;
using Microsoft.Playwright;
using Tests.E2e.PageObjectModels;
using Xunit.Abstractions;

namespace Tests.E2e;

/// <summary>
///     #346: saving to git from the Web UI can carry a message saying what changed.
///     Runs its own container with git enabled (a GIT_TOKEN is what turns it on; no
///     remote is configured, so the token is never sent anywhere) and reads the
///     resulting commits from the bind-mounted config directory. The container runs as
///     the host user, as the docs recommend for a host directory, so the repository it
///     creates belongs to the same user on both sides.
/// </summary>
public class GitCommitMessageTests(ITestOutputHelper output) : IAsyncLifetime {
    private const string _dockerImage = "rackpeek:ci";

    private readonly string _configDir = CreateConfigDirectory();
    private IContainer _container = default!;
    private IPlaywright _playwright = default!;
    private IBrowser _browser = default!;
    private string _baseUrl = default!;

    public async Task InitializeAsync() {
        await File.WriteAllTextAsync(Path.Combine(_configDir, "config.yaml"), "resources: []\n");

        _container = new ContainerBuilder(_dockerImage)
            .WithEnvironment("GIT_TOKEN", "e2e-unused-token")
            .WithCreateParameterModifier(p => p.User = HostUser())
            .WithBindMount(_configDir, "/app/config")
            .WithPortBinding(8080, true)
            .WithWaitStrategy(
                Wait.ForUnixContainer()
                    .UntilHttpRequestIsSucceeded(r => r.ForPort(8080).ForPath("/health")))
            .Build();

        await _container.StartAsync();
        _baseUrl = $"http://127.0.0.1:{_container.GetMappedPublicPort(8080)}";

        _playwright = await Playwright.CreateAsync();
        _browser = await _playwright.Chromium.LaunchAsync(new BrowserTypeLaunchOptions {
            Headless = true,
            Args = ["--disable-dev-shm-usage", "--no-sandbox"]
        });
    }

    [Fact]
    public async Task Saving_with_a_message_commits_with_that_message() {
        IPage page = await OpenHomeAsync();

        await new GitStatusPom(page).SaveAsync("  Added the new NAS  ");

        Assert.Equal("Added the new NAS", LatestCommitMessage());
    }

    [Fact]
    public async Task Saving_without_a_message_uses_the_default_message() {
        IPage page = await OpenHomeAsync();

        await new GitStatusPom(page).SaveAsync();

        Assert.StartsWith("rackpeek: save config ", LatestCommitMessage());
    }

    [Fact]
    public async Task Save_focuses_the_message_box_and_enter_commits() {
        IPage page = await OpenHomeAsync();
        var git = new GitStatusPom(page);

        await git.SaveButton.ClickAsync();
        await Assertions.Expect(git.CommitMessage).ToBeFocusedAsync();
        await page.Keyboard.TypeAsync("Rewired the rack");
        await page.Keyboard.PressAsync("Enter");

        await Assertions.Expect(git.Saved).ToBeVisibleAsync();
        Assert.Equal("Rewired the rack", LatestCommitMessage());
    }

    [Fact]
    public async Task Cancel_closes_the_message_box_without_committing() {
        IPage page = await OpenHomeAsync();
        var git = new GitStatusPom(page);

        await git.SaveButton.ClickAsync();
        await git.CommitMessage.FillAsync("Not yet");
        await page.GetByRole(AriaRole.Button, new() { Name = "Cancel" })
            .Filter(new LocatorFilterOptions { Visible = true }).ClickAsync();

        await Assertions.Expect(git.SaveButton).ToBeVisibleAsync();
        await Assertions.Expect(git.CommitMessage).ToHaveCountAsync(0);
        Assert.Null(LatestCommitMessageOrNull());
    }

    private async Task<IPage> OpenHomeAsync() {
        IPage page = await _browser.NewPageAsync();
        page.PageError += (_, msg) => output.WriteLine($"[PageError] {msg}");

        await page.GotoAsync(_baseUrl);
        await Assertions.Expect(page.GetByTestId("circuit-probe"))
            .ToHaveAttributeAsync("data-circuit-ready", "true");
        return page;
    }

    private string LatestCommitMessage() =>
        LatestCommitMessageOrNull() ?? throw new InvalidOperationException("Nothing was committed.");

    private string? LatestCommitMessageOrNull() {
        using var repo = new Repository(_configDir);
        return repo.Head.Tip?.Message.TrimEnd('\n');
    }

    public async Task DisposeAsync() {
        if (_browser != null)
            await _browser.DisposeAsync();
        _playwright?.Dispose();

        if (_container != null) {
            (var stdout, var stderr) = await _container.GetLogsAsync();
            output.WriteLine(stdout);
            output.WriteLine(stderr);
            await _container.DisposeAsync();
        }

        try {
            Directory.Delete(_configDir, true);
        }
        catch (IOException) {
        }
        catch (UnauthorizedAccessException) {
        }
    }

    private static string CreateConfigDirectory() {
        var dir = Path.Combine(Path.GetTempPath(), $"rpk-git-{Guid.NewGuid():N}");
        Directory.CreateDirectory(dir);
        return dir;
    }

    private static string HostUser() => $"{Id("-u")}:{Id("-g")}";

    private static string Id(string flag) {
        using Process id = Process.Start(new ProcessStartInfo("id", flag) { RedirectStandardOutput = true })!;
        var value = id.StandardOutput.ReadToEnd().Trim();
        id.WaitForExit();
        return value;
    }
}
