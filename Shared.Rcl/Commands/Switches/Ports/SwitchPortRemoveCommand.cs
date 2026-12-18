using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Switches;
using RackPeek.Domain.UseCases.Ports;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.Switches.Ports;

public class SwitchPortRemoveSettings : SwitchNameSettings {
    [CommandOption("--index <INDEX>")] public int Index { get; set; }
}

public class SwitchPortRemoveCommand(IServiceProvider sp)
    : AsyncCommand<SwitchPortRemoveSettings> {
    public override async Task<int> ExecuteAsync(CommandContext context, SwitchPortRemoveSettings settings, CancellationToken cancellationToken) {
        using IServiceScope scope = sp.CreateScope();
        IRemovePortUseCase<Switch> useCase = scope.ServiceProvider.GetRequiredService<IRemovePortUseCase<Switch>>();

        await useCase.ExecuteAsync(settings.Name, settings.Index);

        AnsiConsole.MarkupLine($"[green]Port {settings.Index} removed from switch '{settings.Name}'.[/]");
        return 0;
    }
}
