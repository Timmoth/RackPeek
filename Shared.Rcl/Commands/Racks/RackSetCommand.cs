using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Racks;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.Racks;

public class RackSetSettings : RackNameSettings {
    [CommandOption("--total-u")] public int? TotalU { get; set; }
    [CommandOption("--location")] public string? Location { get; set; }
}

public class RackSetCommand(IServiceProvider provider)
    : AsyncCommand<RackSetSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        RackSetSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        UpdateRackUseCase useCase = scope.ServiceProvider.GetRequiredService<UpdateRackUseCase>();

        await useCase.ExecuteAsync(settings.Name, settings.TotalU, settings.Location);

        AnsiConsole.MarkupLine($"[green]Rack '{settings.Name}' updated.[/]");
        return 0;
    }
}
