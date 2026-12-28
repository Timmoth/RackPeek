using System.ComponentModel;
using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases.Ports;
using Spectre.Console;
using Spectre.Console.Cli;
using PatchPanelResource = RackPeek.Domain.Resources.PatchPanels.PatchPanel;

namespace Shared.Rcl.Commands.PatchPanels.Ports;

public class PatchPanelPortUpdateSettings : PatchPanelNameSettings {
    [CommandOption("--index <INDEX>")]
    [Description("The index of the port to update.")]
    public int Index { get; set; }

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

public class PatchPanelPortUpdateCommand(IServiceProvider sp)
    : AsyncCommand<PatchPanelPortUpdateSettings> {
    protected override async Task<int> ExecuteAsync(CommandContext ctx, PatchPanelPortUpdateSettings s,
        CancellationToken ct) {
        using IServiceScope scope = sp.CreateScope();
        IUpdatePortUseCase<PatchPanelResource> useCase =
            scope.ServiceProvider.GetRequiredService<IUpdatePortUseCase<PatchPanelResource>>();

        await useCase.ExecuteAsync(s.Name, s.Index, s.Type, s.Speed, s.Count);

        AnsiConsole.MarkupLine($"[green]Port #{s.Index} updated on patch panel '{s.Name}'.[/]");
        return 0;
    }
}
