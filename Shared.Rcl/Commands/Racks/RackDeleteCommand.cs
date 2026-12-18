using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases;
using Spectre.Console;
using Spectre.Console.Cli;
using RackResource = RackPeek.Domain.Resources.Racks.Rack;

namespace Shared.Rcl.Commands.Racks;

public class RackNameSettings : CommandSettings {
    [CommandArgument(0, "<name>")] public string Name { get; set; } = default!;
}

public class RackDeleteCommand(IServiceProvider provider)
    : AsyncCommand<RackNameSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        RackNameSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        IDeleteResourceUseCase<RackResource> useCase = scope.ServiceProvider
            .GetRequiredService<IDeleteResourceUseCase<RackResource>>();

        await useCase.ExecuteAsync(settings.Name);

        AnsiConsole.MarkupLine($"[green]Rack '{settings.Name}' deleted.[/]");
        return 0;
    }
}
