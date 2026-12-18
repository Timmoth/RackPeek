using Microsoft.Playwright;

namespace Tests.E2e.PageObjectModels;

/// <summary>
///     The git controls in the header. The layout renders them twice (desktop row and
///     mobile row), so every locator picks the copy that is visible at this viewport.
/// </summary>
public class GitStatusPom(IPage page) {
    private static ILocator Visible(ILocator locator) => locator.Filter(new LocatorFilterOptions { Visible = true });

    public ILocator CommitMessage => Visible(page.GetByTestId("git-commit-message"));
    public ILocator SaveButton => Visible(page.GetByTestId("git-save"));
    public ILocator CommitButton => Visible(page.GetByTestId("git-commit"));
    public ILocator Saved => Visible(page.GetByTestId("git-saved"));

    public async Task SaveAsync(string? message = null) {
        await SaveButton.ClickAsync();

        if (message is not null)
            await CommitMessage.FillAsync(message);

        await CommitButton.ClickAsync();
        await Assertions.Expect(Saved).ToBeVisibleAsync();
    }
}
