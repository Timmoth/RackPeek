using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Racks;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.Racks;

public class RackGetByNameCommand(IServiceProvider provider)
    : AsyncCommand<RackNameSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        RackNameSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        DescribeRackUseCase useCase = scope.ServiceProvider.GetRequiredService<DescribeRackUseCase>();

        RackDescription rack = await useCase.ExecuteAsync(settings.Name);

        AnsiConsole.MarkupLine(
            $"[green]{rack.Name}[/]  Total U: {rack.TotalU}, Location: {rack.Location ?? "Unknown"}");

        return 0;
    }
}
