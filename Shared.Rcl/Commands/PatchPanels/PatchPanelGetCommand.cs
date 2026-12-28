using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.PatchPanels;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.PatchPanels;

public class PatchPanelGetCommand(IServiceProvider provider)
    : AsyncCommand {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        PatchPanelHardwareReportUseCase useCase =
            scope.ServiceProvider.GetRequiredService<PatchPanelHardwareReportUseCase>();

        PatchPanelHardwareReport report = await useCase.ExecuteAsync();

        if (report.PatchPanels.Count == 0) {
            AnsiConsole.MarkupLine("[yellow]No patch panels found.[/]");
            return 0;
        }

        Table table = new Table()
            .Border(TableBorder.Rounded)
            .AddColumn("Name")
            .AddColumn("Model")
            .AddColumn("Ports");

        foreach (PatchPanelHardwareRow patchPanel in report.PatchPanels)
            table.AddRow(
                patchPanel.Name.EscapeMarkup(),
                patchPanel.Model.EscapeMarkup(),
                patchPanel.PortSummary.EscapeMarkup()
            );

        AnsiConsole.Write(table);
        return 0;
    }
}
