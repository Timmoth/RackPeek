using System.ComponentModel;
using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Switches;
using RackPeek.Domain.UseCases.Ports;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.Switches.Ports;

public class SwitchPortAddSettings : SwitchNameSettings {
    [CommandOption("--type")]
    [Description("The port type (e.g., rj45, sfp+).")]
    public string? Type { get; set; }

    [CommandOption("--speed")]
    [Description("The port speed (e.g., 1, 2.5, 10).")]
    public double? Speed { get; set; }

    [CommandOption("--count")]
    [Description("Number of ports of this type.")]
    public int? Count { get; set; }
}

public class SwitchPortAddCommand(IServiceProvider sp)
    : AsyncCommand<SwitchPortAddSettings> {
    public override async Task<int> ExecuteAsync(CommandContext context, SwitchPortAddSettings settings, CancellationToken cancellationToken) {
        using IServiceScope scope = sp.CreateScope();
        IAddPortUseCase<Switch> useCase = scope.ServiceProvider.GetRequiredService<IAddPortUseCase<Switch>>();

        await useCase.ExecuteAsync(settings.Name, settings.Type, settings.Speed, settings.Count);

        AnsiConsole.MarkupLine($"[green]Port added to switch '{settings.Name}'.[/]");
        return 0;
    }
}
