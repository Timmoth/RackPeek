using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources;
using RackPeek.Domain.UseCases;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands;

public class CloneResourceSettings : CommandSettings {
    [CommandArgument(0, "<name>")]
    public string Name { get; set; } = default!;

    [CommandArgument(1, "<new-name>")]
    public string NewName { get; set; } = default!;
}

public class CloneResourceCommand<T>(
    IServiceProvider serviceProvider
) : AsyncCommand<CloneResourceSettings> where T : Resource {
    public override async Task<int> ExecuteAsync(
        CommandContext context,
        CloneResourceSettings settings,
        CancellationToken cancellationToken) {
        using IServiceScope scope = serviceProvider.CreateScope();
        ICloneResourceUseCase<T> useCase = scope.ServiceProvider.GetRequiredService<ICloneResourceUseCase<T>>();

        await useCase.ExecuteAsync(settings.Name, settings.NewName);

        AnsiConsole.MarkupLine(
            $"[green]{Resource.GetKind<T>()} '{settings.Name.EscapeMarkup()}' cloned to '{settings.NewName.EscapeMarkup()}'.[/]");
        return 0;
    }
}
