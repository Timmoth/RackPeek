using Microsoft.Playwright;
using Tests.E2e.Infra;
using Tests.E2e.PageObjectModels;
using Xunit.Abstractions;

namespace Tests.E2e;

public class SystemCardTests(
    PlaywrightFixture fixture,
    ITestOutputHelper output) : E2ETestBase(fixture, output) {
    private readonly PlaywrightFixture _fixture = fixture;
    private readonly ITestOutputHelper _output = output;

    // ============================================================
    // Rename / Clone / Delete Flow
    // ============================================================

    [Fact]
    public async Task User_Can_Rename_Clone_And_Delete_System() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();

        var originalName = $"e2e-sys-{Guid.NewGuid():N}"[..16];
        var renamedName = $"e2e-sys-rn-{Guid.NewGuid():N}"[..16];
        var cloneName = $"e2e-sys-cl-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/systems/list");

            var list = new SystemsListPom(page);
            await list.AssertLoadedAsync();

            await list.AddSystemAsync(originalName);

            if (!page.Url.Contains($"/resources/systems/{originalName}",
                    StringComparison.OrdinalIgnoreCase))
                await list.OpenSystemAsync(originalName);

            var card = new SystemCardPom(page);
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
            await page.WaitForURLAsync("**/systems/list");

            // Delete renamed original
            await page.GotoAsync($"{_fixture.BaseUrl}/resources/systems/{renamedName}");
            await card.AssertVisibleAsync(renamedName);

            await card.DeleteAsync(renamedName);
            await page.WaitForURLAsync("**/systems/list");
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

    // ============================================================
    // Edit Flow
    // ============================================================

    [Fact]
    public async Task User_Can_Edit_And_Save_System() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-sys-edit-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/systems/list");

            var list = new SystemsListPom(page);
            await list.AddSystemAsync(name);

            if (!page.Url.Contains($"/resources/systems/{name}",
                    StringComparison.OrdinalIgnoreCase))
                await list.OpenSystemAsync(name);

            var card = new SystemCardPom(page);
            await card.AssertVisibleAsync(name);

            await card.BeginEditAsync(name);

            // Edit fields
            await card.TypeSelect(name).SelectOptionAsync(new SelectOptionValue { Index = 0 });
            await card.OsInput(name).FillAsync("Ubuntu 22.04");
            await card.CoresInput(name).FillAsync("8");
            await card.RamInput(name).FillAsync("16");

            await card.SaveAsync(name);

            // Verify read mode restored
            await Assertions.Expect(card.EditButton(name)).ToBeVisibleAsync();
        }
        finally {
            await context.CloseAsync();
        }
    }

    [Fact]
    public async Task Saved_values_show_on_the_details_page_without_a_reload() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-sys-show-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/systems/list");

            var list = new SystemsListPom(page);
            await list.AddSystemAsync(name);

            await page.GotoAsync($"{_fixture.BaseUrl}/resources/systems/{name}");

            var card = new SystemCardPom(page);
            await card.AssertVisibleAsync(name);

            await card.BeginEditAsync(name);
            await card.TypeSelect(name).SelectOptionAsync("vm");
            await card.IpInput(name).FillAsync("192.168.0.60");
            await card.SaveAsync(name);

            await Assertions.Expect(card.TypeValue(name)).ToHaveTextAsync("vm");
            await Assertions.Expect(card.IpValue(name)).ToContainTextAsync("192.168.0.60");

            await card.DeleteAsync(name);
        }
        finally {
            await context.CloseAsync();
        }
    }

    [Fact]
    public async Task Enter_saves_the_edit_and_Escape_cancels_it() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-sys-enter-{Guid.NewGuid():N}"[..17];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/systems/list");

            var list = new SystemsListPom(page);
            await list.AddSystemAsync(name);

            await page.GotoAsync($"{_fixture.BaseUrl}/resources/systems/{name}");

            var card = new SystemCardPom(page);
            await card.AssertVisibleAsync(name);

            await card.BeginEditAsync(name);
            await card.IpInput(name).FillAsync("192.168.0.61");
            await card.IpInput(name).PressAsync("Enter");

            await Assertions.Expect(card.SaveButton(name)).Not.ToBeVisibleAsync();
            await Assertions.Expect(card.IpValue(name)).ToContainTextAsync("192.168.0.61");

            await card.BeginEditAsync(name);
            await card.IpInput(name).FillAsync("10.0.0.1");
            await card.IpInput(name).PressAsync("Escape");

            await Assertions.Expect(card.SaveButton(name)).Not.ToBeVisibleAsync();
            await Assertions.Expect(card.IpValue(name)).ToContainTextAsync("192.168.0.61");

            await card.DeleteAsync(name);
        }
        finally {
            await context.CloseAsync();
        }
    }

    [Fact]
    public async Task Saving_Without_Touching_Type_Persists_The_Displayed_Default() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-sys-type-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/systems/list");

            var list = new SystemsListPom(page);
            await list.AddSystemAsync(name);

            if (!page.Url.Contains($"/resources/systems/{name}",
                    StringComparison.OrdinalIgnoreCase))
                await list.OpenSystemAsync(name);

            var card = new SystemCardPom(page);
            await card.AssertVisibleAsync(name);

            // The dropdown shows 'baremetal' for a fresh system; save without
            // touching it — the displayed default must actually persist (#306).
            await card.BeginEditAsync(name);
            await card.SaveAsync(name);

            await Assertions.Expect(card.TypeValue(name)).ToHaveTextAsync("baremetal");

            await page.ReloadAsync();
            await card.AssertVisibleAsync(name);
            await Assertions.Expect(card.TypeValue(name)).ToHaveTextAsync("baremetal");
        }
        finally {
            await context.CloseAsync();
        }
    }

    // ============================================================
    // Cancel Edit
    // ============================================================

    [Fact]
    public async Task User_Can_Cancel_System_Edit() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-sys-cancel-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/systems/list");

            var list = new SystemsListPom(page);
            await list.AddSystemAsync(name);

            if (!page.Url.Contains($"/resources/systems/{name}",
                    StringComparison.OrdinalIgnoreCase))
                await list.OpenSystemAsync(name);

            var card = new SystemCardPom(page);
            await card.AssertVisibleAsync(name);

            await card.BeginEditAsync(name);

            await card.OsInput(name).FillAsync("Should Not Save");

            await card.CancelAsync(name);

            await Assertions.Expect(card.EditButton(name)).ToBeVisibleAsync();
        }
        finally {
            await context.CloseAsync();
        }
    }

    // ============================================================
    // Drive Flow
    // ============================================================

    [Fact]
    public async Task User_Can_Add_And_Edit_System_Drive() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-sys-drive-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/systems/list");

            var list = new SystemsListPom(page);
            await list.AddSystemAsync(name);

            if (!page.Url.Contains($"/resources/systems/{name}",
                    StringComparison.OrdinalIgnoreCase))
                await list.OpenSystemAsync(name);

            var card = new SystemCardPom(page);
            await card.AssertVisibleAsync(name);

            await card.AddDriveAsync(name, "ssd", 512);
        }
        finally {
            await context.CloseAsync();
        }
    }


    [Fact]
    public async Task Escape_closes_a_dialog_without_saving() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-sys-esc-{Guid.NewGuid():N}"[..15];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/systems/list");

            var list = new SystemsListPom(page);
            await list.AddSystemAsync(name);

            await page.GotoAsync($"{_fixture.BaseUrl}/resources/systems/{name}");

            var card = new SystemCardPom(page);
            await card.AssertVisibleAsync(name);

            TagsPom tags = card.Tags;
            await tags.AddButton("system").ClickAsync();
            await Assertions.Expect(tags.Modal("system")).ToBeVisibleAsync();

            await tags.ModalInput("system").FillAsync("discarded");
            await page.Keyboard.PressAsync("Escape");

            await Assertions.Expect(tags.Modal("system")).Not.ToBeVisibleAsync();
            await Assertions.Expect(tags.Tag("system", "discarded")).Not.ToBeVisibleAsync();

            await card.DeleteAsync(name);
        }
        finally {
            await context.CloseAsync();
        }
    }

    [Fact]
    public async Task User_Can_Add_And_Remove_Tags_From_System_Card() {
        (IBrowserContext context, IPage page) = await CreatePageAsync();
        var name = $"e2e-ap-{Guid.NewGuid():N}"[..16];

        try {
            await page.GotoAsync($"{_fixture.BaseUrl}/systems/list");

            var list = new SystemsListPom(page);
            await list.AssertLoadedAsync();

            await list.AddSystemAsync(name);
            await page.WaitForURLAsync($"**/resources/systems/{name}");

            var card = new SystemCardPom(page);
            await card.AssertVisibleAsync(name);

            TagsPom tags = card.Tags;

            // -------------------------------------------------
            // Add multiple tags in one modal interaction
            // -------------------------------------------------

            await tags.AddTagsAsync("system", "Foo", "Bar", "Baz");

            await tags.AssertTagVisibleAsync("system", "Foo");
            await tags.AssertTagVisibleAsync("system", "Bar");
            await tags.AssertTagVisibleAsync("system", "Baz");

            // -------------------------------------------------
            // Remove a single tag
            // -------------------------------------------------

            await tags.RemoveTagAsync("system", "Bar");

            await tags.AssertTagNotVisibleAsync("system", "Bar");
            await tags.AssertTagVisibleAsync("system", "Foo");
            await tags.AssertTagVisibleAsync("system", "Baz");

            // -------------------------------------------------
            // Reload to verify persistence
            // -------------------------------------------------

            await page.ReloadAsync();

            await tags.AssertTagVisibleAsync("system", "Foo");
            await tags.AssertTagVisibleAsync("system", "Baz");
            await tags.AssertTagNotVisibleAsync("system", "Bar");

            await context.CloseAsync();
        }
        finally {
            await context.CloseAsync();
        }
    }
}
