using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases.RackPlacements;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.RackPlacements;

public class RackPlacementClearCommand(IServiceProvider provider)
    : AsyncCommand<RackPlacementNameSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        RackPlacementNameSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        ClearRackPlacementUseCase useCase = scope.ServiceProvider.GetRequiredService<ClearRackPlacementUseCase>();

        await useCase.ExecuteAsync(settings.Name);

        AnsiConsole.MarkupLine($"[green]'{settings.Name}' removed from its rack.[/]");
        return 0;
    }
}
