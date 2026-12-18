using Microsoft.Playwright;
using Tests.E2e.Infra;
using Tests.E2e.PageObjectModels;
using Xunit.Abstractions;

namespace Tests.E2e;

public class ServiceCardTests(
    PlaywrightFixture fixture,
    ITestOutputHelper output) : E2ETestBase(fixture, output) {
    private readonly PlaywrightFixture _fixture = fixture;
    private readonly ITestOutputHelper _output = output;

    [Fact]
    public async Task Non_web_service_urls_are_text_on_the_card_and_list() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"svc-{Guid.NewGuid():N}";
        const string address = "javascript:void(0)";
        try {
            var list = new ServicesListPom(page);
            await list.GotoAsync(_fixture.BaseUrl);
            await list.AddServiceAsync(name);
            var card = new ServiceCardPom(page);
            await card.BeginEditAsync(name);
            await card.UrlInput(name).FillAsync(address);
            await card.SaveAsync(name);
            await Assertions.Expect(card.UrlValue(name)).ToHaveTextAsync(address);
            Assert.Null(await card.UrlValue(name).GetAttributeAsync("href"));

            await list.GotoAsync(_fixture.BaseUrl);
            await Assertions.Expect(list.ServiceListItem(name)).ToContainTextAsync(address);
            await Assertions.Expect(list.ServiceListItem(name).GetByRole(AriaRole.Link)).ToHaveCountAsync(1);
            await list.OpenServiceAsync(name);
            await card.DeleteAsync(name);
        }
        finally {
            await context.CloseAsync();
        }
    }

    [Fact]
    public async Task Multiple_published_endpoints_are_visible_on_the_service_card() {
        await _fixture.WriteConfigAsync("""
            version: 5
            resources:
              - kind: Service
                name: multi-endpoint-service
                network:
                  ip: 192.168.1.10
                  port: 8096
                  protocol: TCP
                endpoints:
                  - ip: 192.168.1.10
                    port: 8096
                    protocol: TCP
                  - ip: 192.168.1.11
                    port: 8920
                    protocol: UDP
            """);

        (IBrowserContext context, IPage page) = await CreatePageAsync();

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/resources/services/multi-endpoint-service");
            await Assertions.Expect(page.GetByTestId("service-published-endpoints")).ToBeVisibleAsync();
            await Assertions.Expect(page.GetByTestId("service-published-endpoint").Nth(0))
                .ToHaveTextAsync("192.168.1.10:8096 TCP");
            await Assertions.Expect(page.GetByTestId("service-published-endpoint").Nth(1))
                .ToHaveTextAsync("192.168.1.11:8920 UDP");
        }
        catch {
            (string Stdout, string Stderr) logs = await _fixture.ReadLogsAsync();
            _output.WriteLine(logs.Stdout);
            _output.WriteLine(logs.Stderr);
            throw;
        }
        finally {
            await context.CloseAsync();
        }
    }

    // =============================================================
    // Rename / Clone / Delete Flow
    // =============================================================

    [Fact]
    public async Task User_Can_Rename_Clone_And_Delete_Service_From_Details_Page() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();

        var originalName = $"e2e-svc-{Guid.NewGuid():N}"[..16];
        var renamedName = $"e2e-svc-rn-{Guid.NewGuid():N}"[..16];
        var cloneName = $"e2e-svc-cl-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/services/list");

            var list = new ServicesListPom(page);
            await list.AssertLoadedAsync();

            await list.AddServiceAsync(originalName);

            if (!page.Url.Contains($"/resources/services/{originalName}",
                    StringComparison.OrdinalIgnoreCase))
                await list.OpenServiceAsync(originalName);

            var card = new ServiceCardPom(page);
            await card.AssertVisibleAsync(originalName);

            // -------------------------
            // Rename
            // -------------------------
            await card.RenameAsync(originalName, renamedName);
            await card.AssertVisibleAsync(renamedName);

            // -------------------------
            // Clone
            // -------------------------
            await card.CloneAsync(renamedName, cloneName);
            await card.AssertVisibleAsync(cloneName);

            // -------------------------
            // Delete clone
            // -------------------------
            await card.DeleteAsync(cloneName);
            await page.WaitForURLAsync("**/services/list");

            // Delete renamed original
            await page.GotoAsync($"{_fixture.BaseUrl}/resources/services/{renamedName}");
            await card.AssertVisibleAsync(renamedName);

            await card.DeleteAsync(renamedName);
            await page.WaitForURLAsync("**/services/list");
        }
        catch (Exception) {
            _output.WriteLine("TEST FAILED — Capturing diagnostics");
            _output.WriteLine($"Current URL: {page.Url}");

            var html = await page.ContentAsync();
            _output.WriteLine("==== DOM SNAPSHOT START ====");
            _output.WriteLine(html);
            _output.WriteLine("==== DOM SNAPSHOT END ====");

            throw;
        }
        finally {
            await context.CloseAsync();
        }
    }

    // =============================================================
    // Edit Flow Test
    // =============================================================

    [Fact]
    public async Task User_Can_Edit_And_Save_Service() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-svc-edit-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/services/list");

            var list = new ServicesListPom(page);
            await list.AddServiceAsync(name);

            if (!page.Url.Contains($"/resources/services/{name}",
                    StringComparison.OrdinalIgnoreCase))
                await list.OpenServiceAsync(name);

            var card = new ServiceCardPom(page);
            await card.AssertVisibleAsync(name);

            await card.BeginEditAsync(name);

            // Fill via proper test ids
            await card.IpInput(name).FillAsync("127.0.0.1");
            await card.PortInput(name).FillAsync("8080");
            await card.ProtocolInput(name).FillAsync("http");
            await card.UrlInput(name).FillAsync("http://localhost:8080");

            await card.SaveAsync(name);

            // Verify edit mode exited
            await Assertions.Expect(card.EditButton(name)).ToBeVisibleAsync();

            // Verify persisted values
            await Assertions.Expect(card.IpValue(name)).ToHaveTextAsync("127.0.0.1");
            await Assertions.Expect(card.PortValue(name)).ToHaveTextAsync("8080");
            await Assertions.Expect(card.ProtocolValue(name)).ToHaveTextAsync("http");
        }
        finally {
            await context.CloseAsync();
        }
    }

    [Fact]
    public async Task Enter_saves_the_service_edit_and_Escape_cancels_it() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-svc-enter-{Guid.NewGuid():N}"[..17];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/services/list");

            var list = new ServicesListPom(page);
            await list.AddServiceAsync(name);

            if (!page.Url.Contains($"/resources/services/{name}",
                    StringComparison.OrdinalIgnoreCase))
                await list.OpenServiceAsync(name);

            var card = new ServiceCardPom(page);
            await card.AssertVisibleAsync(name);

            await card.BeginEditAsync(name);
            await card.PortInput(name).FillAsync("8443");
            await card.PortInput(name).PressAsync("Enter");

            await Assertions.Expect(card.EditButton(name)).ToBeVisibleAsync();
            await Assertions.Expect(card.PortValue(name)).ToHaveTextAsync("8443");

            await card.BeginEditAsync(name);
            await card.PortInput(name).FillAsync("9999");
            await card.PortInput(name).PressAsync("Escape");

            await Assertions.Expect(card.EditButton(name)).ToBeVisibleAsync();
            await Assertions.Expect(card.PortValue(name)).ToHaveTextAsync("8443");

            await card.DeleteAsync(name);
        }
        finally {
            await context.CloseAsync();
        }
    }

    // =============================================================
    // Cancel Edit Test
    // =============================================================

    [Fact]
    public async Task User_Can_Cancel_Edit_Without_Saving() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-svc-cancel-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/services/list");

            var list = new ServicesListPom(page);
            await list.AddServiceAsync(name);

            if (!page.Url.Contains($"/resources/services/{name}",
                    StringComparison.OrdinalIgnoreCase))
                await list.OpenServiceAsync(name);

            var card = new ServiceCardPom(page);
            await card.AssertVisibleAsync(name);

            await card.BeginEditAsync(name);

            await card.IpInput(name).FillAsync("should-not-save");

            await card.CancelAsync(name);

            // Confirm edit mode exited
            await Assertions.Expect(card.EditButton(name)).ToBeVisibleAsync();

            // Confirm value did NOT persist
            await Assertions.Expect(card.IpValue(name)).Not.ToBeVisibleAsync();
        }
        finally {
            await context.CloseAsync();
        }
    }


    [Fact]
    public async Task User_Can_Add_And_Remove_Tags_From_Service_Card() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-ap-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/services/list");

            var list = new ServicesListPom(page);
            await list.AssertLoadedAsync();

            await list.AddServiceAsync(name);
            await page.WaitForURLAsync($"**/resources/services/{name}");

            var card = new ServiceCardPom(page);
            await card.AssertVisibleAsync(name);

            TagsPom tags = card.Tags;

            // -------------------------------------------------
            // Add multiple tags in one modal interaction
            // -------------------------------------------------

            await tags.AddTagsAsync("service", "Foo", "Bar", "Baz");

            await tags.AssertTagVisibleAsync("service", "Foo");
            await tags.AssertTagVisibleAsync("service", "Bar");
            await tags.AssertTagVisibleAsync("service", "Baz");

            // -------------------------------------------------
            // Remove a single tag
            // -------------------------------------------------

            await tags.RemoveTagAsync("service", "Bar");

            await tags.AssertTagNotVisibleAsync("service", "Bar");
            await tags.AssertTagVisibleAsync("service", "Foo");
            await tags.AssertTagVisibleAsync("service", "Baz");

            // -------------------------------------------------
            // Reload to verify persistence
            // -------------------------------------------------

            await page.ReloadAsync();

            await tags.AssertTagVisibleAsync("service", "Foo");
            await tags.AssertTagVisibleAsync("service", "Baz");
            await tags.AssertTagNotVisibleAsync("service", "Bar");

            await context.CloseAsync();
        }
        finally {
            await context.CloseAsync();
        }
    }
}
