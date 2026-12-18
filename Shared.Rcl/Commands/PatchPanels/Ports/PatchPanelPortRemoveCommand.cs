using System.ComponentModel;
using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases.Ports;
using Spectre.Console;
using Spectre.Console.Cli;
using PatchPanelResource = RackPeek.Domain.Resources.PatchPanels.PatchPanel;

namespace Shared.Rcl.Commands.PatchPanels.Ports;

public class PatchPanelPortRemoveSettings : PatchPanelNameSettings {
    [CommandOption("--index <INDEX>")]
    [Description("The index of the port to remove.")]
    public int Index { get; set; }
}

public class PatchPanelPortRemoveCommand(IServiceProvider sp)
    : AsyncCommand<PatchPanelPortRemoveSettings> {
    protected override async Task<int> ExecuteAsync(CommandContext ctx, PatchPanelPortRemoveSettings s,
        CancellationToken ct) {
        using IServiceScope scope = sp.CreateScope();
        IRemovePortUseCase<PatchPanelResource> useCase =
            scope.ServiceProvider.GetRequiredService<IRemovePortUseCase<PatchPanelResource>>();

        await useCase.ExecuteAsync(s.Name, s.Index);

        AnsiConsole.MarkupLine($"[green]Port #{s.Index} removed from patch panel '{s.Name}'.[/]");
        return 0;
    }
}
