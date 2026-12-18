using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.PatchPanels;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.PatchPanels;

public class PatchPanelGetByNameCommand(IServiceProvider provider)
    : AsyncCommand<PatchPanelNameSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        PatchPanelNameSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        DescribePatchPanelUseCase useCase = scope.ServiceProvider.GetRequiredService<DescribePatchPanelUseCase>();

        PatchPanelDescription patchPanel = await useCase.ExecuteAsync(settings.Name);

        AnsiConsole.MarkupLine(
            $"[green]{patchPanel.Name}[/]  Model: {patchPanel.Model ?? "Unknown"}, Ports: {patchPanel.PortSummary}");

        return 0;
    }
}
