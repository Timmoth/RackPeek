using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Routers;
using Shared.Rcl.Commands;
using Spectre.Console;
using Spectre.Console.Cli;
using System.Globalization;

namespace Shared.Rcl.Commands.Routers;

public class RouterReportCommand(
    IServiceProvider serviceProvider
) : AsyncCommand {
    public override async Task<int> ExecuteAsync(CommandContext context, CancellationToken cancellationToken) {
        using IServiceScope scope = serviceProvider.CreateScope();
        RouterHardwareReportUseCase useCase = scope.ServiceProvider.GetRequiredService<RouterHardwareReportUseCase>();

        RouterHardwareReport report = await useCase.ExecuteAsync();

        if (report.Routers.Count == 0) {
            AnsiConsole.MarkupLine("[yellow]No Routers found.[/]");
            return 0;
        }

        Table table = new Table()
            .Border(TableBorder.Rounded)
            .AddColumn("Name")
            .AddColumn("Model")
            .AddColumn("Managed")
            .AddColumn("PoE")
            .AddColumn("Ports")
            .AddColumn("Max Speed")
            .AddColumn("Port Summary");

        foreach (RouterHardwareRow s in report.Routers)
            table.AddRow(
                s.Name.EscapeMarkup(),
                s.Model.EscapeMarkup(),
                s.Managed ? "[green]yes[/]" : "[red]no[/]",
                s.Poe ? "[green]yes[/]" : "[red]no[/]",
                s.TotalPorts.ToString(CultureInfo.InvariantCulture),
                $"{s.MaxPortSpeedGb}G",
                s.PortSummary.EscapeMarkup()
            );

        AnsiConsole.Write(table);
        return 0;
    }
}
