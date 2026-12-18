using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Routers;
using RackPeek.Domain.UseCases.Ports;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.Routers.Ports;

public class RouterPortRemoveSettings : RouterNameSettings {
    [CommandOption("--index <INDEX>")] public int Index { get; set; }
}

public class RouterPortRemoveCommand(IServiceProvider sp)
    : AsyncCommand<RouterPortRemoveSettings> {
    public override async Task<int> ExecuteAsync(CommandContext context, RouterPortRemoveSettings settings, CancellationToken cancellationToken) {
        using IServiceScope scope = sp.CreateScope();
        IRemovePortUseCase<Router> useCase = scope.ServiceProvider.GetRequiredService<IRemovePortUseCase<Router>>();

        await useCase.ExecuteAsync(settings.Name, settings.Index);

        AnsiConsole.MarkupLine($"[green]Port {settings.Index} removed from router '{settings.Name}'.[/]");
        return 0;
    }
}
