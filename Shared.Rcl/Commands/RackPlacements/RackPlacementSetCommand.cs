using System.ComponentModel;
using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.UseCases.RackPlacements;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.RackPlacements;

public class RackPlacementNameSettings : CommandSettings {
    [CommandArgument(0, "<name>")] public string Name { get; set; } = default!;
}

public class RackPlacementSetSettings : RackPlacementNameSettings {
    [CommandOption("--rack <RACK>")]
    [Description("The name of the Rack resource to place this resource in.")]
    public string Rack { get; set; } = default!;

    [CommandOption("--start-u <STARTU>")]
    [Description("The lowest U position occupied, counted from the bottom of the rack (U1).")]
    public int StartU { get; set; }

    [CommandOption("--u-height <UHEIGHT>")]
    [Description("How many U this resource occupies.")]
    public int UHeight { get; set; } = 1;
}

/// <summary>
///     Not nested under any one kind's command branch — any resource can be
///     rack-mounted, and several may share one U slot (a 1U organizer carrying a
///     handful of unrelated small devices), so there is one command for every kind
///     rather than a copy under each.
/// </summary>
public class RackPlacementSetCommand(IServiceProvider provider)
    : AsyncCommand<RackPlacementSetSettings> {
    protected override async Task<int> ExecuteAsync(
        CommandContext context,
        RackPlacementSetSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = provider.CreateScope();
        SetRackPlacementUseCase useCase = scope.ServiceProvider.GetRequiredService<SetRackPlacementUseCase>();

        await useCase.ExecuteAsync(settings.Name, settings.Rack, settings.StartU, settings.UHeight);

        AnsiConsole.MarkupLine(
            $"[green]'{settings.Name}' placed in rack '{settings.Rack}' at U{settings.StartU} (height {settings.UHeight}).[/]");
        return 0;
    }
}
