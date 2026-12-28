using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases.Labels;
using Spectre.Console;
using Spectre.Console.Cli;
using PatchPanelResource = RackPeek.Domain.Resources.PatchPanels.PatchPanel;

namespace Shared.Rcl.Commands.PatchPanels.Labels;

public class PatchPanelLabelAddSettings : PatchPanelNameSettings {
    [CommandOption("--key <KEY>")] public string Key { get; set; } = default!;
    [CommandOption("--value <VALUE>")] public string Value { get; set; } = default!;
}

public class PatchPanelLabelAddCommand(IServiceProvider serviceProvider) : AsyncCommand<PatchPanelLabelAddSettings> {
    protected override async Task<int> ExecuteAsync(CommandContext context, PatchPanelLabelAddSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = serviceProvider.CreateScope();
        IAddLabelUseCase<PatchPanelResource> useCase = scope.ServiceProvider.GetRequiredService<IAddLabelUseCase<PatchPanelResource>>();
        await useCase.ExecuteAsync(settings.Name, settings.Key, settings.Value);
        AnsiConsole.MarkupLine($"[green]Label '{settings.Key}' added to '{settings.Name}'.[/]");
        return 0;
    }
}
