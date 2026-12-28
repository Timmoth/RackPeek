using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases;
using Spectre.Console;
using Spectre.Console.Cli;
using PatchPanelResource = RackPeek.Domain.Resources.PatchPanels.PatchPanel;

namespace Shared.Rcl.Commands.PatchPanels.Rename;

public class PatchPanelRenameSettings : PatchPanelNameSettings {
    [CommandArgument(1, "<new-name>")]
    public string NewName { get; set; } = default!;
}

public class PatchPanelRenameCommand(
    IServiceProvider serviceProvider
) : AsyncCommand<PatchPanelRenameSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        PatchPanelRenameSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = serviceProvider.CreateScope();
        IRenameResourceUseCase<PatchPanelResource> renameUseCase = scope.ServiceProvider.GetRequiredService<IRenameResourceUseCase<PatchPanelResource>>();

        await renameUseCase.ExecuteAsync(settings.Name, settings.NewName);

        AnsiConsole.MarkupLine($"[green]Patch panel '{settings.Name}' renamed to '{settings.NewName}'.[/]");
        return 0;
    }
}
