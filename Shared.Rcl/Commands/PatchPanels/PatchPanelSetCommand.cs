using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.PatchPanels;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.PatchPanels;

public class PatchPanelSetSettings : PatchPanelNameSettings {
    [CommandOption("--model")] public string? Model { get; set; }
}

public class PatchPanelSetCommand(IServiceProvider provider)
    : AsyncCommand<PatchPanelSetSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        PatchPanelSetSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        UpdatePatchPanelUseCase useCase = scope.ServiceProvider.GetRequiredService<UpdatePatchPanelUseCase>();

        await useCase.ExecuteAsync(settings.Name, settings.Model);

        AnsiConsole.MarkupLine($"[green]Patch panel '{settings.Name}' updated.[/]");
        return 0;
    }
}
