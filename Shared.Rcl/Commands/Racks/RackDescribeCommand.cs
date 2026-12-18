using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Racks;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.Racks;

public class RackDescribeCommand(IServiceProvider provider)
    : AsyncCommand<RackNameSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        RackNameSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        DescribeRackUseCase useCase = scope.ServiceProvider.GetRequiredService<DescribeRackUseCase>();

        RackDescription rack = await useCase.ExecuteAsync(settings.Name);

        Grid grid = new Grid()
            .AddColumn()
            .AddColumn();

        grid.AddRow("Name:", rack.Name.EscapeMarkup());
        grid.AddRow("Total U:", rack.TotalU.ToString());
        grid.AddRow("Location:", (rack.Location ?? "Unknown").EscapeMarkup());
        grid.AddRow("Occupants:", rack.Occupants.Count == 0
            ? "None"
            : string.Join(", ", rack.Occupants.Select(o => o.EscapeMarkup())));

        if (rack.Labels.Count > 0)
            grid.AddRow("Labels:", string.Join(", ", rack.Labels.Select(kvp => $"{kvp.Key.EscapeMarkup()}: {kvp.Value.EscapeMarkup()}")));

        AnsiConsole.Write(new Panel(grid).Header("Rack").Border(BoxBorder.Rounded));

        return 0;
    }
}
