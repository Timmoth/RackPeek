using System.ComponentModel;
using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases.Ports;
using Spectre.Console;
using Spectre.Console.Cli;
using PatchPanelResource = RackPeek.Domain.Resources.PatchPanels.PatchPanel;

namespace Shared.Rcl.Commands.PatchPanels.Ports;

public class PatchPanelPortAddSettings : PatchPanelNameSettings {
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

public class PatchPanelPortAddCommand(IServiceProvider sp)
    : AsyncCommand<PatchPanelPortAddSettings> {
    protected override async Task<int> ExecuteAsync(CommandContext ctx, PatchPanelPortAddSettings s,
        CancellationToken ct) {
        using IServiceScope scope = sp.CreateScope();
        IAddPortUseCase<PatchPanelResource> useCase =
            scope.ServiceProvider.GetRequiredService<IAddPortUseCase<PatchPanelResource>>();

        await useCase.ExecuteAsync(s.Name, s.Type, s.Speed, s.Count);

        AnsiConsole.MarkupLine($"[green]Port added to patch panel '{s.Name}'.[/]");
        return 0;
    }
}
