using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases.Labels;
using Spectre.Console;
using Spectre.Console.Cli;
using PatchPanelResource = RackPeek.Domain.Resources.PatchPanels.PatchPanel;

namespace Shared.Rcl.Commands.PatchPanels.Labels;

public class PatchPanelLabelRemoveSettings : PatchPanelNameSettings {
    [CommandOption("--key <KEY>")] public string Key { get; set; } = default!;
}

public class PatchPanelLabelRemoveCommand(IServiceProvider serviceProvider) : AsyncCommand<PatchPanelLabelRemoveSettings> {
    protected override async Task<int> ExecuteAsync(CommandContext context, PatchPanelLabelRemoveSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = serviceProvider.CreateScope();
        IRemoveLabelUseCase<PatchPanelResource> useCase = scope.ServiceProvider.GetRequiredService<IRemoveLabelUseCase<PatchPanelResource>>();
        await useCase.ExecuteAsync(settings.Name, settings.Key);
        AnsiConsole.MarkupLine($"[green]Label '{settings.Key}' removed from '{settings.Name}'.[/]");
        return 0;
    }
}
