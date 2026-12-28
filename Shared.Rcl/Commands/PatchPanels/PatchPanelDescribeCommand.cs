using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.PatchPanels;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.PatchPanels;

public class PatchPanelDescribeCommand(IServiceProvider provider)
    : AsyncCommand<PatchPanelNameSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        PatchPanelNameSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        DescribePatchPanelUseCase useCase = scope.ServiceProvider.GetRequiredService<DescribePatchPanelUseCase>();

        PatchPanelDescription patchPanel = await useCase.ExecuteAsync(settings.Name);

        Grid grid = new Grid()
            .AddColumn()
            .AddColumn();

        grid.AddRow("Name:", patchPanel.Name.EscapeMarkup());
        grid.AddRow("Model:", (patchPanel.Model ?? "Unknown").EscapeMarkup());
        grid.AddRow("Ports:", patchPanel.PortSummary.EscapeMarkup());

        if (patchPanel.Labels.Count > 0)
            grid.AddRow("Labels:", string.Join(", ", patchPanel.Labels.Select(kvp => $"{kvp.Key.EscapeMarkup()}: {kvp.Value.EscapeMarkup()}")));

        AnsiConsole.Write(new Panel(grid).Header("Patch Panel").Border(BoxBorder.Rounded));

        return 0;
    }
}
