using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases.Labels;
using Spectre.Console;
using Spectre.Console.Cli;
using RackResource = RackPeek.Domain.Resources.Racks.Rack;

namespace Shared.Rcl.Commands.Racks.Labels;

public class RackLabelAddSettings : RackNameSettings {
    [CommandOption("--key <KEY>")] public string Key { get; set; } = default!;
    [CommandOption("--value <VALUE>")] public string Value { get; set; } = default!;
}

public class RackLabelAddCommand(IServiceProvider serviceProvider) : AsyncCommand<RackLabelAddSettings> {
    protected override async Task<int> ExecuteAsync(CommandContext context, RackLabelAddSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = serviceProvider.CreateScope();
        IAddLabelUseCase<RackResource> useCase = scope.ServiceProvider.GetRequiredService<IAddLabelUseCase<RackResource>>();
        await useCase.ExecuteAsync(settings.Name, settings.Key, settings.Value);
        AnsiConsole.MarkupLine($"[green]Label '{settings.Key}' added to '{settings.Name}'.[/]");
        return 0;
    }
}
