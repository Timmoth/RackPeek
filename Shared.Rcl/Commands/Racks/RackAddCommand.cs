using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases;
using Spectre.Console;
using Spectre.Console.Cli;
using RackResource = RackPeek.Domain.Resources.Racks.Rack;

namespace Shared.Rcl.Commands.Racks;

public class RackAddSettings : CommandSettings {
    [CommandArgument(0, "<name>")] public string Name { get; set; } = default!;
}

public class RackAddCommand(IServiceProvider provider)
    : AsyncCommand<RackAddSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        RackAddSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        IAddResourceUseCase<RackResource> useCase = scope.ServiceProvider
            .GetRequiredService<IAddResourceUseCase<RackResource>>();

        await useCase.ExecuteAsync(settings.Name);

        AnsiConsole.MarkupLine($"[green]Rack '{settings.Name}' added.[/]");
        return 0;
    }
}
