using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases;
using Spectre.Console;
using Spectre.Console.Cli;
using RackResource = RackPeek.Domain.Resources.Racks.Rack;

namespace Shared.Rcl.Commands.Racks.Rename;

public class RackRenameSettings : RackNameSettings {
    [CommandArgument(1, "<new-name>")]
    public string NewName { get; set; } = default!;
}

public class RackRenameCommand(
    IServiceProvider serviceProvider
) : AsyncCommand<RackRenameSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        RackRenameSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = serviceProvider.CreateScope();
        IRenameResourceUseCase<RackResource> renameUseCase = scope.ServiceProvider.GetRequiredService<IRenameResourceUseCase<RackResource>>();

        await renameUseCase.ExecuteAsync(settings.Name, settings.NewName);

        AnsiConsole.MarkupLine($"[green]Rack '{settings.Name}' renamed to '{settings.NewName}'.[/]");
        return 0;
    }
}
