using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases;
using Spectre.Console;
using Spectre.Console.Cli;
using PatchPanelResource = RackPeek.Domain.Resources.PatchPanels.PatchPanel;

namespace Shared.Rcl.Commands.PatchPanels;

public class PatchPanelAddSettings : CommandSettings {
    [CommandArgument(0, "<name>")] public string Name { get; set; } = default!;
}

public class PatchPanelAddCommand(IServiceProvider provider)
    : AsyncCommand<PatchPanelAddSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        PatchPanelAddSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        IAddResourceUseCase<PatchPanelResource> useCase = scope.ServiceProvider
            .GetRequiredService<IAddResourceUseCase<PatchPanelResource>>();

        await useCase.ExecuteAsync(settings.Name);

        AnsiConsole.MarkupLine($"[green]Patch panel '{settings.Name}' added.[/]");
        return 0;
    }
}
