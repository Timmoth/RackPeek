using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Firewalls;
using Shared.Rcl.Commands;
using Spectre.Console;
using Spectre.Console.Cli;
using System.Globalization;

namespace Shared.Rcl.Commands.Firewalls;

public class FirewallReportCommand(
    IServiceProvider serviceProvider
) : AsyncCommand {
    public override async Task<int> ExecuteAsync(CommandContext context, CancellationToken cancellationToken) {
        using IServiceScope scope = serviceProvider.CreateScope();
        FirewallHardwareReportUseCase useCase =
            scope.ServiceProvider.GetRequiredService<FirewallHardwareReportUseCase>();

        FirewallHardwareReport report = await useCase.ExecuteAsync();

        if (report.Firewalls.Count == 0) {
            AnsiConsole.MarkupLine("[yellow]No Firewalls found.[/]");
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

        foreach (FirewallHardwareRow s in report.Firewalls)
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
