using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain.Resources.Firewalls;
using RackPeek.Domain.UseCases.Ports;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl.Commands.Firewalls.Ports;

public class FirewallPortRemoveSettings : FirewallNameSettings {
    [CommandOption("--index <INDEX>")] public int Index { get; set; }
}

public class FirewallPortRemoveCommand(IServiceProvider sp)
    : AsyncCommand<FirewallPortRemoveSettings> {
    public override async Task<int> ExecuteAsync(CommandContext context, FirewallPortRemoveSettings settings, CancellationToken cancellationToken) {
        using IServiceScope scope = sp.CreateScope();
        IRemovePortUseCase<Firewall> useCase = scope.ServiceProvider.GetRequiredService<IRemovePortUseCase<Firewall>>();

        await useCase.ExecuteAsync(settings.Name, settings.Index);

        AnsiConsole.MarkupLine($"[green]Port {settings.Index} removed from firewall '{settings.Name}'.[/]");
        return 0;
    }
}
