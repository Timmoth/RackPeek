using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases.Labels;
using Spectre.Console;
using Spectre.Console.Cli;
using RackResource = RackPeek.Domain.Resources.Racks.Rack;

namespace Shared.Rcl.Commands.Racks.Labels;

public class RackLabelRemoveSettings : RackNameSettings {
    [CommandOption("--key <KEY>")] public string Key { get; set; } = default!;
}

public class RackLabelRemoveCommand(IServiceProvider serviceProvider) : AsyncCommand<RackLabelRemoveSettings> {
    protected override async Task<int> ExecuteAsync(CommandContext context, RackLabelRemoveSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = serviceProvider.CreateScope();
        IRemoveLabelUseCase<RackResource> useCase = scope.ServiceProvider.GetRequiredService<IRemoveLabelUseCase<RackResource>>();
        await useCase.ExecuteAsync(settings.Name, settings.Key);
        AnsiConsole.MarkupLine($"[green]Label '{settings.Key}' removed from '{settings.Name}'.[/]");
        return 0;
    }
}
