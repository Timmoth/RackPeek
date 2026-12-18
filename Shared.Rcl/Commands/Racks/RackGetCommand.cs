using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Racks;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.Racks;

public class RackGetCommand(IServiceProvider provider)
    : AsyncCommand {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        RackReportUseCase useCase = scope.ServiceProvider.GetRequiredService<RackReportUseCase>();

        RackReport report = await useCase.ExecuteAsync();

        if (report.Racks.Count == 0) {
            AnsiConsole.MarkupLine("[yellow]No racks found.[/]");
            return 0;
        }

        Table table = new Table()
            .Border(TableBorder.Rounded)
            .AddColumn("Name")
            .AddColumn("Total U")
            .AddColumn("Location");

        foreach (RackRow rack in report.Racks)
            table.AddRow(
                rack.Name.EscapeMarkup(),
                rack.TotalU.ToString(),
                rack.Location.EscapeMarkup()
            );

        AnsiConsole.Write(table);
        return 0;
    }
}
