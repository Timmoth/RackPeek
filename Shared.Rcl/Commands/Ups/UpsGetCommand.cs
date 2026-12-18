using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.UpsUnits;
using Shared.Rcl.Commands;
using Spectre.Console;
using Spectre.Console.Cli;
using System.Globalization;

namespace Shared.Rcl.Commands.Ups;

public class UpsGetCommand(IServiceProvider provider)
    : AsyncCommand {
    public override async Task<int> ExecuteAsync(
        CommandContext context,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        UpsHardwareReportUseCase useCase = scope.ServiceProvider.GetRequiredService<UpsHardwareReportUseCase>();

        UpsHardwareReport report = await useCase.ExecuteAsync();

        if (report.UpsUnits.Count == 0) {
            AnsiConsole.MarkupLine("[yellow]No UPS units found.[/]");
            return 0;
        }

        Table table = new Table()
            .Border(TableBorder.Rounded)
            .AddColumn("Name")
            .AddColumn("Model")
            .AddColumn("VA");

        foreach (UpsHardwareRow ups in report.UpsUnits)
            table.AddRow(
                ups.Name.EscapeMarkup(),
                ups.Model.EscapeMarkup(),
                ups.Va.ToString(CultureInfo.InvariantCulture)
            );

        AnsiConsole.Write(table);
        return 0;
    }
}
