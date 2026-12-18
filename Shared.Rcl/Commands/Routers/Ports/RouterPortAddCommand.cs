using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Routers;
using RackPeek.Domain.UseCases.Ports;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.Routers.Ports;

public class RouterPortAddSettings : RouterNameSettings {
    [CommandOption("--type")] public string? Type { get; set; }
    [CommandOption("--speed")] public double? Speed { get; set; }
    [CommandOption("--count")] public int? Count { get; set; }
}

public class RouterPortAddCommand(IServiceProvider sp)
    : AsyncCommand<RouterPortAddSettings> {
    public override async Task<int> ExecuteAsync(CommandContext context, RouterPortAddSettings settings, CancellationToken cancellationToken) {
        using IServiceScope scope = sp.CreateScope();
        IAddPortUseCase<Router> useCase = scope.ServiceProvider.GetRequiredService<IAddPortUseCase<Router>>();

        await useCase.ExecuteAsync(settings.Name, settings.Type, settings.Speed, settings.Count);

        AnsiConsole.MarkupLine($"[green]Port added to router '{settings.Name}'.[/]");
        return 0;
    }
}
