using System.ComponentModel;
using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.OtherHardware;
using RackPeek.Domain.UseCases.Ports;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.OtherHardware.Ports;

public class OtherPortRemoveSettings : OtherNameSettings {
    [CommandOption("--index <INDEX>")]
    [Description("The index of the port to remove.")]
    public int Index { get; set; }
}

public class OtherPortRemoveCommand(IServiceProvider sp)
    : AsyncCommand<OtherPortRemoveSettings> {
    public override async Task<int> ExecuteAsync(CommandContext context, OtherPortRemoveSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = sp.CreateScope();
        IRemovePortUseCase<Other> useCase = scope.ServiceProvider.GetRequiredService<IRemovePortUseCase<Other>>();

        await useCase.ExecuteAsync(settings.Name, settings.Index);

        AnsiConsole.MarkupLine($"[green]Port #{settings.Index} removed from other hardware '{settings.Name}'.[/]");
        return 0;
    }
}
