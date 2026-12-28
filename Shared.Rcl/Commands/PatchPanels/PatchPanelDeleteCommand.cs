using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases;
using Spectre.Console;
using Spectre.Console.Cli;
using PatchPanelResource = RackPeek.Domain.Resources.PatchPanels.PatchPanel;

namespace Shared.Rcl.Commands.PatchPanels;

public class PatchPanelNameSettings : CommandSettings {
    [CommandArgument(0, "<name>")] public string Name { get; set; } = default!;
}

public class PatchPanelDeleteCommand(IServiceProvider provider)
    : AsyncCommand<PatchPanelNameSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        PatchPanelNameSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        IDeleteResourceUseCase<PatchPanelResource> useCase = scope.ServiceProvider
            .GetRequiredService<IDeleteResourceUseCase<PatchPanelResource>>();

        await useCase.ExecuteAsync(settings.Name);

        AnsiConsole.MarkupLine($"[green]Patch panel '{settings.Name}' deleted.[/]");
        return 0;
    }
}
