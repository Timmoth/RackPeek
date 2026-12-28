using System.ComponentModel.DataAnnotations;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using RackPeek.Domain;
using RackPeek.Domain.Helpers;
using RackPeek.Domain.Persistence;
using RackPeek.Domain.Persistence.Yaml;
using RackPeek.Domain.Resources.AccessPoints;
using RackPeek.Domain.Resources.Desktops;
using RackPeek.Domain.Resources.Firewalls;
using RackPeek.Domain.Resources.Laptops;
using RackPeek.Domain.Resources.Routers;
using RackPeek.Domain.Resources.Servers;
using RackPeek.Domain.Resources.Services;
using RackPeek.Domain.Resources.Switches;
using RackPeek.Domain.Resources.SystemResources;
using Shared.Rcl.Commands;
using Shared.Rcl.Commands.AccessPoints;
using Shared.Rcl.Commands.AccessPoints.Labels;
using Shared.Rcl.Commands.AccessPoints.Rename;
using Shared.Rcl.Commands.Connections;
using Shared.Rcl.Commands.Desktops;
using Shared.Rcl.Commands.Desktops.Cpus;
using Shared.Rcl.Commands.Desktops.Drive;
using Shared.Rcl.Commands.Desktops.Gpus;
using Shared.Rcl.Commands.Desktops.Labels;
using Shared.Rcl.Commands.Desktops.Nics;
using Shared.Rcl.Commands.Desktops.Rename;
using Shared.Rcl.Commands.Discovery;
using Shared.Rcl.Commands.Exporters;
using Shared.Rcl.Commands.Firewalls;
using Shared.Rcl.Commands.Firewalls.Labels;
using Shared.Rcl.Commands.Firewalls.Ports;
using Shared.Rcl.Commands.Firewalls.Rename;
using Shared.Rcl.Commands.Graph;
using Shared.Rcl.Commands.Laptops;
using Shared.Rcl.Commands.Laptops.Cpus;
using Shared.Rcl.Commands.Laptops.Drive;
using Shared.Rcl.Commands.Laptops.Gpus;
using Shared.Rcl.Commands.Laptops.Labels;
using Shared.Rcl.Commands.Laptops.Nics;
using Shared.Rcl.Commands.Laptops.Rename;
using Shared.Rcl.Commands.Routers;
using Shared.Rcl.Commands.Routers.Labels;
using Shared.Rcl.Commands.Routers.Ports;
using Shared.Rcl.Commands.Routers.Rename;
using Shared.Rcl.Commands.Servers;
using Shared.Rcl.Commands.Servers.Cpus;
using Shared.Rcl.Commands.Servers.Drives;
using Shared.Rcl.Commands.Servers.Gpus;
using Shared.Rcl.Commands.Servers.Labels;
using Shared.Rcl.Commands.Servers.Nics;
using Shared.Rcl.Commands.Servers.Rename;
using Shared.Rcl.Commands.Services;
using Shared.Rcl.Commands.Services.Labels;
using Shared.Rcl.Commands.Services.Rename;
using Shared.Rcl.Commands.Switches;
using Shared.Rcl.Commands.Switches.Labels;
using Shared.Rcl.Commands.Switches.Ports;
using Shared.Rcl.Commands.Switches.Rename;
using Shared.Rcl.Commands.Systems;
using Shared.Rcl.Commands.Systems.Labels;
using Shared.Rcl.Commands.Systems.Rename;
using Shared.Rcl.Commands.OtherHardware;
using Shared.Rcl.Commands.OtherHardware.Labels;
using Shared.Rcl.Commands.OtherHardware.Ports;
using Shared.Rcl.Commands.OtherHardware.Rename;
using Shared.Rcl.Commands.PatchPanels;
using Shared.Rcl.Commands.PatchPanels.Labels;
using Shared.Rcl.Commands.PatchPanels.Ports;
using Shared.Rcl.Commands.PatchPanels.Rename;
using Shared.Rcl.Commands.RackPlacements;
using Shared.Rcl.Commands.Racks;
using Shared.Rcl.Commands.Racks.Labels;
using Shared.Rcl.Commands.Racks.Rename;
using Shared.Rcl.Commands.Tags;
using Shared.Rcl.Commands.Ups;
using Shared.Rcl.Commands.Ups.Labels;
using Shared.Rcl.Commands.Ups.Ports;
using Shared.Rcl.Commands.Ups.Rename;
using Spectre.Console;
using Spectre.Console.Cli;

namespace Shared.Rcl;

public static class CliBootstrap {
    private static string[]? _lastArgs;
    private static CommandApp? _app;

    private static bool _showingHelp;

    public static void SetContext(string[] args, CommandApp app) {
        _lastArgs = args;
        _app = app;
    }

    public static async Task RegisterInternals(
        IServiceCollection services,
        IConfiguration configuration,
        string yamlDir,
        string yamlFile) {
        services.AddSingleton(configuration);
        var appBasePath = AppContext.BaseDirectory;

        // The store lives next to the binary, which is fine when rpk is run from its
        // own directory but not when it is dropped somewhere read-only — a container,
        // or /usr/local/bin as a non-root user. `rpk discover` is designed to run on
        // machines that hold no inventory at all, so an unavailable store must not stop
        // the process starting; commands that actually need one fail when they use it.
        var resolvedYamlDir = Path.IsPathRooted(yamlDir)
            ? yamlDir
            : Path.Combine(appBasePath, yamlDir);

        var fullYamlPath = Path.Combine(resolvedYamlDir, yamlFile);

        try {
            Directory.CreateDirectory(resolvedYamlDir);

            if (!File.Exists(fullYamlPath)) await File.WriteAllTextAsync(fullYamlPath, "");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) {
            await System.Console.Error.WriteLineAsync(
                $"Warning: cannot use the config at {fullYamlPath} ({ex.Message}). " +
                "Continuing with an empty inventory — reads will show nothing, and " +
                "writes are refused until the config can be read.");
        }

        services.AddLogging();
        services.AddScoped<RackPeekConfigMigrationDeserializer>();
        services.AddScoped<IResourceYamlMigrationService, ResourceYamlMigrationService>();

        ServiceProvider b = services.BuildServiceProvider();

        var collection = new YamlResourceCollection(
            fullYamlPath,
            new PhysicalTextFileStore(),
            new ResourceCollection(),
            b.GetRequiredService<IResourceYamlMigrationService>());


        try {
            await collection.LoadAsync();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) {
            // Unreadable store, warned about above. A malformed config is a different
            // matter and is still allowed to fail loudly — the user has one to fix.
            await System.Console.Error.WriteLineAsync($"Warning: could not read {fullYamlPath} ({ex.Message}).");
        }
        catch (ConfigLoadException) {
            // A damaged config must not stop the process starting — `rpk discover` and
            // `--help` do not need the inventory, and the web UI is how someone fixes
            // the file. The failure is recorded on the collection, so every command
            // that does touch the inventory fails with it instead of reporting an
            // empty one (#337).
        }
        services.AddSingleton<IResourceCollection>(collection);

        // Infrastructure
        services.AddYamlRepos();

        // Application (also registers the discovery probes, for every host)
        services.AddUseCases();
        services.AddCommands();
    }

    public static void BuildApp(CommandApp app) {
        // Spectre bootstrap
        app.Configure(config => {
            config.SetApplicationName("rpk");
            config.ValidateExamples();

            // Without this an unknown or mistyped option is silently dropped and the
            // command reports success having done nothing with it.
            config.UseStrictParsing();
            config.SetApplicationVersion(RpkConstants.Version);

            config.SetExceptionHandler(HandleException);

            // Global summary
            config.AddCommand<GetTotalSummaryCommand>("summary")
                .WithDescription("Show a summarized report of all resources in the system.");

            // ----------------------------
            // Server commands (CRUD-style)
            // ----------------------------
            config.AddBranch("servers", server => {
                server.SetDescription("Manage servers and their components.");

                server.AddCommand<ServerReportCommand>("summary")
                    .WithDescription("Show a summarized hardware report for all servers.");

                server.AddCommand<ServerAddCommand>("add").WithDescription("Add a new server to the inventory.");

                server.AddCommand<ServerGetByNameCommand>("get")
                    .WithDescription("List all servers or retrieve a specific server by name.");

                server.AddCommand<ServerDescribeCommand>("describe")
                    .WithDescription("Display detailed information about a specific server.");

                server.AddCommand<ServerSetCommand>("set").WithDescription("Update properties of an existing server.");

                server.AddCommand<ServerDeleteCommand>("del").WithDescription("Delete a server from the inventory.");

                server.AddCommand<ServerRenameCommand>("rename")
                    .WithDescription("Rename a server to a new name.");

                server.AddCommand<CloneResourceCommand<Server>>("clone")
                    .WithDescription("Copy a server under a new name.");

                server.AddCommand<ServerTreeCommand>("tree")
                    .WithDescription("Display the dependency tree of a server.");

                // Server CPUs
                server.AddBranch("cpu", cpu => {
                    cpu.SetDescription("Manage CPUs attached to a server.");

                    cpu.AddCommand<ServerCpuAddCommand>("add").WithDescription("Add a CPU to a specific server.");

                    cpu.AddCommand<ServerCpuSetCommand>("set").WithDescription("Update configuration of a server CPU.");

                    cpu.AddCommand<ServerCpuRemoveCommand>("del").WithDescription("Remove a CPU from a server.");
                });

                // Server Drives
                server.AddBranch("drive", drive => {
                    drive.SetDescription("Manage drives attached to a server.");

                    drive.AddCommand<ServerDriveAddCommand>("add").WithDescription("Add a storage drive to a server.");

                    drive.AddCommand<ServerDriveUpdateCommand>("set")
                        .WithDescription("Update properties of a server drive.");

                    drive.AddCommand<ServerDriveRemoveCommand>("del").WithDescription("Remove a drive from a server.");
                });

                // Server GPUs
                server.AddBranch("gpu", gpu => {
                    gpu.SetDescription("Manage GPUs attached to a server.");

                    gpu.AddCommand<ServerGpuAddCommand>("add").WithDescription("Add a GPU to a server.");

                    gpu.AddCommand<ServerGpuUpdateCommand>("set").WithDescription("Update properties of a server GPU.");

                    gpu.AddCommand<ServerGpuRemoveCommand>("del").WithDescription("Remove a GPU from a server.");
                });

                // Server NICs
                server.AddBranch("nic", nic => {
                    nic.SetDescription("Manage network interface cards (NICs) for a server.");

                    nic.AddCommand<ServerNicAddCommand>("add").WithDescription("Add a NIC to a server.");

                    nic.AddCommand<ServerNicUpdateCommand>("set").WithDescription("Update properties of a server NIC.");

                    nic.AddCommand<ServerNicRemoveCommand>("del").WithDescription("Remove a NIC from a server.");
                });

                // Server Labels
                server.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a server.");

                    label.AddCommand<ServerLabelAddCommand>("add").WithDescription("Add a label to a server.");

                    label.AddCommand<ServerLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a server.");
                });

                // Server Tags
                server.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a server.");
                    tag.AddCommand<TagAddCommand<Server>>("add").WithDescription("Add a tag to a server.");
                    tag.AddCommand<TagRemoveCommand<Server>>("remove").WithDescription("Remove a tag from a server.");
                });
            });

            // ----------------------------
            // Switch commands
            // ----------------------------
            config.AddBranch("switches", switches => {
                switches.SetDescription("Manage network switches.");

                switches.AddCommand<SwitchReportCommand>("summary")
                    .WithDescription("Show a hardware report for all switches.");

                switches.AddCommand<SwitchAddCommand>("add")
                    .WithDescription("Add a new network switch to the inventory.");

                switches.AddCommand<SwitchGetCommand>("list").WithDescription("List all switches in the system.");

                switches.AddCommand<SwitchGetByNameCommand>("get")
                    .WithDescription("Retrieve details of a specific switch by name.");

                switches.AddCommand<SwitchDescribeCommand>("describe")
                    .WithDescription("Show detailed information about a switch.");

                switches.AddCommand<SwitchSetCommand>("set").WithDescription("Update properties of a switch.");

                switches.AddCommand<SwitchDeleteCommand>("del").WithDescription("Delete a switch from the inventory.");

                switches.AddCommand<SwitchRenameCommand>("rename")
                    .WithDescription("Rename a switch to a new name.");

                switches.AddCommand<CloneResourceCommand<Switch>>("clone")
                    .WithDescription("Copy a switch under a new name.");

                switches.AddBranch("port", port => {
                    port.SetDescription("Manage ports on a network switch.");

                    port.AddCommand<SwitchPortAddCommand>("add").WithDescription("Add a port to a switch.");

                    port.AddCommand<SwitchPortUpdateCommand>("set").WithDescription("Update a switch port.");

                    port.AddCommand<SwitchPortRemoveCommand>("del").WithDescription("Remove a port from a switch.");
                });

                switches.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a switch.");
                    label.AddCommand<SwitchLabelAddCommand>("add").WithDescription("Add a label to a switch.");
                    label.AddCommand<SwitchLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a switch.");
                });

                switches.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a switch.");
                    tag.AddCommand<TagAddCommand<Switch>>("add").WithDescription("Add a tag to a switch.");
                    tag.AddCommand<TagRemoveCommand<Switch>>("remove").WithDescription("Remove a tag from a switch.");
                });
            });

            // ----------------------------
            // Routers commands
            // ----------------------------
            config.AddBranch("routers", routers => {
                routers.SetDescription("Manage network routers.");

                routers.AddCommand<RouterReportCommand>("summary")
                    .WithDescription("Show a hardware report for all routers.");

                routers.AddCommand<RouterAddCommand>("add")
                    .WithDescription("Add a new network router to the inventory.");

                routers.AddCommand<RouterGetCommand>("list").WithDescription("List all routers in the system.");

                routers.AddCommand<RouterGetByNameCommand>("get")
                    .WithDescription("Retrieve details of a specific router by name.");

                routers.AddCommand<RouterDescribeCommand>("describe")
                    .WithDescription("Show detailed information about a router.");

                routers.AddCommand<RouterSetCommand>("set").WithDescription("Update properties of a router.");

                routers.AddCommand<RouterDeleteCommand>("del").WithDescription("Delete a router from the inventory.");

                routers.AddCommand<RouterRenameCommand>("rename")
                    .WithDescription("Rename a router to a new name.");

                routers.AddCommand<CloneResourceCommand<Router>>("clone")
                    .WithDescription("Copy a router under a new name.");

                routers.AddBranch("port", port => {
                    port.SetDescription("Manage ports on a router.");

                    port.AddCommand<RouterPortAddCommand>("add").WithDescription("Add a port to a router.");

                    port.AddCommand<RouterPortUpdateCommand>("set").WithDescription("Update a router port.");

                    port.AddCommand<RouterPortRemoveCommand>("del").WithDescription("Remove a port from a router.");
                });

                routers.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a router.");
                    label.AddCommand<RouterLabelAddCommand>("add").WithDescription("Add a label to a router.");
                    label.AddCommand<RouterLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a router.");
                });

                routers.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a router.");
                    tag.AddCommand<TagAddCommand<Router>>("add").WithDescription("Add a tag to a router.");
                    tag.AddCommand<TagRemoveCommand<Router>>("remove").WithDescription("Remove a tag from a router.");
                });
            });

            // ----------------------------
            // Firewalls commands
            // ----------------------------
            config.AddBranch("firewalls", firewalls => {
                firewalls.SetDescription("Manage firewalls.");

                firewalls.AddCommand<FirewallReportCommand>("summary")
                    .WithDescription("Show a hardware report for all firewalls.");

                firewalls.AddCommand<FirewallAddCommand>("add").WithDescription("Add a new firewall to the inventory.");

                firewalls.AddCommand<FirewallGetCommand>("list").WithDescription("List all firewalls in the system.");

                firewalls.AddCommand<FirewallGetByNameCommand>("get")
                    .WithDescription("Retrieve details of a specific firewall by name.");

                firewalls.AddCommand<FirewallDescribeCommand>("describe")
                    .WithDescription("Show detailed information about a firewall.");

                firewalls.AddCommand<FirewallSetCommand>("set").WithDescription("Update properties of a firewall.");

                firewalls.AddCommand<FirewallDeleteCommand>("del")
                    .WithDescription("Delete a firewall from the inventory.");

                firewalls.AddCommand<FirewallRenameCommand>("rename")
                    .WithDescription("Rename a firewall to a new name.");

                firewalls.AddCommand<CloneResourceCommand<Firewall>>("clone")
                    .WithDescription("Copy a firewall under a new name.");

                firewalls.AddBranch("port", port => {
                    port.SetDescription("Manage ports on a firewall.");

                    port.AddCommand<FirewallPortAddCommand>("add").WithDescription("Add a port to a firewall.");

                    port.AddCommand<FirewallPortUpdateCommand>("set").WithDescription("Update a firewall port.");

                    port.AddCommand<FirewallPortRemoveCommand>("del").WithDescription("Remove a port from a firewall.");
                });

                firewalls.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a firewall.");
                    label.AddCommand<FirewallLabelAddCommand>("add").WithDescription("Add a label to a firewall.");
                    label.AddCommand<FirewallLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a firewall.");
                });

                firewalls.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a firewall.");
                    tag.AddCommand<TagAddCommand<Firewall>>("add").WithDescription("Add a tag to a firewall.");
                    tag.AddCommand<TagRemoveCommand<Firewall>>("remove")
                        .WithDescription("Remove a tag from a firewall.");
                });
            });

            // ----------------------------
            // System commands
            // ----------------------------
            config.AddBranch("systems", system => {
                system.SetDescription("Manage systems and their dependencies.");

                system.AddCommand<SystemReportCommand>("summary")
                    .WithDescription("Show a summary report for all systems.");

                system.AddCommand<SystemAddCommand>("add").WithDescription("Add a new system to the inventory.");

                system.AddCommand<SystemGetCommand>("list").WithDescription("List all systems.");

                system.AddCommand<SystemGetByNameCommand>("get").WithDescription("Retrieve a system by name.");

                system.AddCommand<SystemDescribeCommand>("describe")
                    .WithDescription("Display detailed information about a system.");

                system.AddCommand<SystemSetCommand>("set").WithDescription("Update properties of a system.");

                system.AddCommand<SystemDeleteCommand>("del").WithDescription("Delete a system from the inventory.");

                system.AddCommand<SystemRenameCommand>("rename")
                    .WithDescription("Rename a system to a new name.");

                system.AddCommand<CloneResourceCommand<SystemResource>>("clone")
                    .WithDescription("Copy a system under a new name.");

                system.AddCommand<SystemTreeCommand>("tree")
                    .WithDescription("Display the dependency tree for a system.");

                system.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a system.");
                    label.AddCommand<SystemLabelAddCommand>("add").WithDescription("Add a label to a system.");
                    label.AddCommand<SystemLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a system.");
                });

                system.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a system.");
                    tag.AddCommand<TagAddCommand<SystemResource>>("add").WithDescription("Add a tag to a system.");
                    tag.AddCommand<TagRemoveCommand<SystemResource>>("remove")
                        .WithDescription("Remove a tag from a system.");
                });
            });

            // ----------------------------
            // Access Points
            // ----------------------------
            config.AddBranch("accesspoints", ap => {
                ap.SetDescription("Manage access points (short name: ap).");

                ap.AddCommand<AccessPointReportCommand>("summary")
                    .WithDescription("Show a hardware report for all access points.");

                ap.AddCommand<AccessPointAddCommand>("add").WithDescription("Add a new access point.");

                ap.AddCommand<AccessPointGetCommand>("list").WithDescription("List all access points.");

                ap.AddCommand<AccessPointGetByNameCommand>("get").WithDescription("Retrieve an access point by name.");

                ap.AddCommand<AccessPointDescribeCommand>("describe")
                    .WithDescription("Show detailed information about an access point.");

                ap.AddCommand<AccessPointSetCommand>("set").WithDescription("Update properties of an access point.");

                ap.AddCommand<AccessPointDeleteCommand>("del").WithDescription("Delete an access point.");

                ap.AddCommand<AccessPointRenameCommand>("rename")
                    .WithDescription("Rename an access point to a new name.");

                ap.AddCommand<CloneResourceCommand<AccessPoint>>("clone")
                    .WithDescription("Copy an access point under a new name.");

                ap.AddBranch("label", label => {
                    label.SetDescription("Manage labels on an access point.");
                    label.AddCommand<AccessPointLabelAddCommand>("add")
                        .WithDescription("Add a label to an access point.");
                    label.AddCommand<AccessPointLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from an access point.");
                });

                ap.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on an access point.");
                    tag.AddCommand<TagAddCommand<AccessPoint>>("add")
                        .WithDescription("Add a tag to an access point.");
                    tag.AddCommand<TagRemoveCommand<AccessPoint>>("remove")
                        .WithDescription("Remove a tag from an access point.");
                });
            }).WithAlias("ap");

            // ----------------------------
            // UPS units
            // ----------------------------
            config.AddBranch("ups", ups => {
                ups.SetDescription("Manage UPS units.");

                ups.AddCommand<UpsReportCommand>("summary")
                    .WithDescription("Show a hardware report for all UPS units.");

                ups.AddCommand<UpsAddCommand>("add").WithDescription("Add a new UPS unit.");

                ups.AddCommand<UpsGetCommand>("list").WithDescription("List all UPS units.");

                ups.AddCommand<UpsGetByNameCommand>("get").WithDescription("Retrieve a UPS unit by name.");

                ups.AddCommand<UpsDescribeCommand>("describe")
                    .WithDescription("Show detailed information about a UPS unit.");

                ups.AddCommand<UpsSetCommand>("set").WithDescription("Update properties of a UPS unit.");

                ups.AddCommand<UpsDeleteCommand>("del").WithDescription("Delete a UPS unit.");

                ups.AddCommand<UpsRenameCommand>("rename")
                    .WithDescription("Rename a UPS unit to a new name.");

                ups.AddCommand<CloneResourceCommand<RackPeek.Domain.Resources.UpsUnits.Ups>>("clone")
                    .WithDescription("Copy a UPS unit under a new name.");

                ups.AddBranch("port", port => {
                    port.SetDescription("Manage ports on a UPS unit.");

                    port.AddCommand<UpsPortAddCommand>("add").WithDescription("Add a port to a UPS unit.");

                    port.AddCommand<UpsPortUpdateCommand>("set").WithDescription("Update a UPS unit port.");

                    port.AddCommand<UpsPortRemoveCommand>("del").WithDescription("Remove a port from a UPS unit.");
                });

                ups.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a UPS unit.");
                    label.AddCommand<UpsLabelAddCommand>("add").WithDescription("Add a label to a UPS unit.");
                    label.AddCommand<UpsLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a UPS unit.");
                });

                ups.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a UPS unit.");
                    tag.AddCommand<TagAddCommand<RackPeek.Domain.Resources.UpsUnits.Ups>>("add")
                        .WithDescription("Add a tag to a UPS unit.");
                    tag.AddCommand<TagRemoveCommand<RackPeek.Domain.Resources.UpsUnits.Ups>>("remove")
                        .WithDescription("Remove a tag from a UPS unit.");
                });
            });

            // ----------------------------
            // Other hardware
            // ----------------------------
            config.AddBranch("other", other => {
                other.SetDescription("Manage other hardware that doesn't fit an existing category.");

                other.AddCommand<OtherReportCommand>("summary")
                    .WithDescription("Show a hardware report for all other hardware.");

                other.AddCommand<OtherAddCommand>("add").WithDescription("Add new other hardware.");

                other.AddCommand<OtherGetCommand>("list").WithDescription("List all other hardware.");

                other.AddCommand<OtherGetByNameCommand>("get").WithDescription("Retrieve other hardware by name.");

                other.AddCommand<OtherDescribeCommand>("describe")
                    .WithDescription("Show detailed information about other hardware.");

                other.AddCommand<OtherSetCommand>("set").WithDescription("Update properties of other hardware.");

                other.AddCommand<OtherDeleteCommand>("del").WithDescription("Delete other hardware.");

                other.AddCommand<OtherRenameCommand>("rename")
                    .WithDescription("Rename other hardware to a new name.");

                other.AddCommand<CloneResourceCommand<RackPeek.Domain.Resources.OtherHardware.Other>>("clone")
                    .WithDescription("Copy other hardware under a new name.");

                other.AddBranch("port", port => {
                    port.SetDescription("Manage ports on other hardware.");

                    port.AddCommand<OtherPortAddCommand>("add").WithDescription("Add a port to other hardware.");

                    port.AddCommand<OtherPortUpdateCommand>("set").WithDescription("Update an other hardware port.");

                    port.AddCommand<OtherPortRemoveCommand>("del")
                        .WithDescription("Remove a port from other hardware.");
                });

                other.AddBranch("label", label => {
                    label.SetDescription("Manage labels on other hardware.");
                    label.AddCommand<OtherLabelAddCommand>("add").WithDescription("Add a label to other hardware.");
                    label.AddCommand<OtherLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from other hardware.");
                });

                other.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on other hardware.");
                    tag.AddCommand<TagAddCommand<RackPeek.Domain.Resources.OtherHardware.Other>>("add")
                        .WithDescription("Add a tag to other hardware.");
                    tag.AddCommand<TagRemoveCommand<RackPeek.Domain.Resources.OtherHardware.Other>>("remove")
                        .WithDescription("Remove a tag from other hardware.");
                });
            });

            // ----------------------------
            // Racks
            // ----------------------------
            config.AddBranch("rack", rack => {
                rack.SetDescription("Manage rack enclosures that hold rack-mounted resources.");

                rack.AddCommand<RackReportCommand>("summary")
                    .WithDescription("Show a report for all racks.");

                rack.AddCommand<RackAddCommand>("add").WithDescription("Add a new rack.");

                rack.AddCommand<RackGetCommand>("list").WithDescription("List all racks.");

                rack.AddCommand<RackGetByNameCommand>("get").WithDescription("Retrieve a rack by name.");

                rack.AddCommand<RackDescribeCommand>("describe")
                    .WithDescription("Show detailed information about a rack, including its occupants.");

                rack.AddCommand<RackSetCommand>("set").WithDescription("Update properties of a rack.");

                rack.AddCommand<RackDeleteCommand>("del").WithDescription("Delete a rack.");

                rack.AddCommand<RackRenameCommand>("rename")
                    .WithDescription("Rename a rack to a new name.");

                rack.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a rack.");
                    label.AddCommand<RackLabelAddCommand>("add").WithDescription("Add a label to a rack.");
                    label.AddCommand<RackLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a rack.");
                });

                rack.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a rack.");
                    tag.AddCommand<TagAddCommand<RackPeek.Domain.Resources.Racks.Rack>>("add")
                        .WithDescription("Add a tag to a rack.");
                    tag.AddCommand<TagRemoveCommand<RackPeek.Domain.Resources.Racks.Rack>>("remove")
                        .WithDescription("Remove a tag from a rack.");
                });
            });

            // ----------------------------
            // Patch panels
            // ----------------------------
            config.AddBranch("patchpanel", patchPanel => {
                patchPanel.SetDescription("Manage patch panels.");

                patchPanel.AddCommand<PatchPanelReportCommand>("summary")
                    .WithDescription("Show a hardware report for all patch panels.");

                patchPanel.AddCommand<PatchPanelAddCommand>("add").WithDescription("Add a new patch panel.");

                patchPanel.AddCommand<PatchPanelGetCommand>("list").WithDescription("List all patch panels.");

                patchPanel.AddCommand<PatchPanelGetByNameCommand>("get")
                    .WithDescription("Retrieve a patch panel by name.");

                patchPanel.AddCommand<PatchPanelDescribeCommand>("describe")
                    .WithDescription("Show detailed information about a patch panel.");

                patchPanel.AddCommand<PatchPanelSetCommand>("set")
                    .WithDescription("Update properties of a patch panel.");

                patchPanel.AddCommand<PatchPanelDeleteCommand>("del").WithDescription("Delete a patch panel.");

                patchPanel.AddCommand<PatchPanelRenameCommand>("rename")
                    .WithDescription("Rename a patch panel to a new name.");

                patchPanel.AddBranch("port", port => {
                    port.SetDescription("Manage ports on a patch panel.");

                    port.AddCommand<PatchPanelPortAddCommand>("add")
                        .WithDescription("Add a port to a patch panel.");

                    port.AddCommand<PatchPanelPortUpdateCommand>("set")
                        .WithDescription("Update a patch panel port.");

                    port.AddCommand<PatchPanelPortRemoveCommand>("del")
                        .WithDescription("Remove a port from a patch panel.");
                });

                patchPanel.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a patch panel.");
                    label.AddCommand<PatchPanelLabelAddCommand>("add")
                        .WithDescription("Add a label to a patch panel.");
                    label.AddCommand<PatchPanelLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a patch panel.");
                });

                patchPanel.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a patch panel.");
                    tag.AddCommand<TagAddCommand<RackPeek.Domain.Resources.PatchPanels.PatchPanel>>("add")
                        .WithDescription("Add a tag to a patch panel.");
                    tag.AddCommand<TagRemoveCommand<RackPeek.Domain.Resources.PatchPanels.PatchPanel>>("remove")
                        .WithDescription("Remove a tag from a patch panel.");
                });
            });

            // ----------------------------
            // Rack placement (any resource kind; not nested under one kind's branch
            // because any kind can be rack-mounted, and several may share one U slot)
            // ----------------------------
            config.AddBranch("rackplacement", rackPlacement => {
                rackPlacement.SetDescription("Place or remove any resource in a rack.");

                rackPlacement.AddCommand<RackPlacementSetCommand>("set")
                    .WithDescription("Place a resource in a rack at a given U position.");

                rackPlacement.AddCommand<RackPlacementClearCommand>("clear")
                    .WithDescription("Remove a resource from its rack.");
            });

            // ----------------------------
            // Desktops
            // ----------------------------
            config.AddBranch("desktops", desktops => {
                desktops.SetDescription("Manage desktop computers and their components.");

                // CRUD
                desktops.AddCommand<DesktopAddCommand>("add").WithDescription("Add a new desktop.");
                desktops.AddCommand<DesktopGetCommand>("list").WithDescription("List all desktops.");
                desktops.AddCommand<DesktopGetByNameCommand>("get").WithDescription("Retrieve a desktop by name.");
                desktops.AddCommand<DesktopDescribeCommand>("describe")
                    .WithDescription("Show detailed information about a desktop.");
                desktops.AddCommand<DesktopSetCommand>("set").WithDescription("Update properties of a desktop.");
                desktops.AddCommand<DesktopDeleteCommand>("del")
                    .WithDescription("Delete a desktop from the inventory.");

                desktops.AddCommand<DesktopRenameCommand>("rename")
                    .WithDescription("Rename a desktop to a new name.");

                desktops.AddCommand<CloneResourceCommand<Desktop>>("clone")
                    .WithDescription("Copy a desktop under a new name.");

                desktops.AddCommand<DesktopReportCommand>("summary")
                    .WithDescription("Show a summarized hardware report for all desktops.");
                desktops.AddCommand<DesktopTreeCommand>("tree")
                    .WithDescription("Display the dependency tree for a desktop.");

                // CPU
                desktops.AddBranch("cpu", cpu => {
                    cpu.SetDescription("Manage CPUs attached to desktops.");
                    cpu.AddCommand<DesktopCpuAddCommand>("add").WithDescription("Add a CPU to a desktop.");
                    cpu.AddCommand<DesktopCpuSetCommand>("set").WithDescription("Update a desktop CPU.");
                    cpu.AddCommand<DesktopCpuRemoveCommand>("del").WithDescription("Remove a CPU from a desktop.");
                });

                // Drives
                desktops.AddBranch("drive", drive => {
                    drive.SetDescription("Manage storage drives attached to desktops.");
                    drive.AddCommand<DesktopDriveAddCommand>("add").WithDescription("Add a drive to a desktop.");
                    drive.AddCommand<DesktopDriveSetCommand>("set").WithDescription("Update a desktop drive.");
                    drive.AddCommand<DesktopDriveRemoveCommand>("del")
                        .WithDescription("Remove a drive from a desktop.");
                });

                // GPUs
                desktops.AddBranch("gpu", gpu => {
                    gpu.SetDescription("Manage GPUs attached to desktops.");
                    gpu.AddCommand<DesktopGpuAddCommand>("add").WithDescription("Add a GPU to a desktop.");
                    gpu.AddCommand<DesktopGpuSetCommand>("set").WithDescription("Update a desktop GPU.");
                    gpu.AddCommand<DesktopGpuRemoveCommand>("del").WithDescription("Remove a GPU from a desktop.");
                });

                // NICs
                desktops.AddBranch("nic", nic => {
                    nic.SetDescription("Manage network interface cards (NICs) for desktops.");
                    nic.AddCommand<DesktopNicAddCommand>("add").WithDescription("Add a NIC to a desktop.");
                    nic.AddCommand<DesktopNicSetCommand>("set").WithDescription("Update a desktop NIC.");
                    nic.AddCommand<DesktopNicRemoveCommand>("del").WithDescription("Remove a NIC from a desktop.");
                });

                desktops.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a desktop.");
                    label.AddCommand<DesktopLabelAddCommand>("add").WithDescription("Add a label to a desktop.");
                    label.AddCommand<DesktopLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a desktop.");
                });

                desktops.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a desktop.");
                    tag.AddCommand<TagAddCommand<Desktop>>("add").WithDescription("Add a tag to a desktop.");
                    tag.AddCommand<TagRemoveCommand<Desktop>>("remove")
                        .WithDescription("Remove a tag from a desktop.");
                });
            });

            // ----------------------------
            // Laptops
            // ----------------------------
            config.AddBranch("laptops", laptops => {
                laptops.SetDescription("Manage Laptop computers and their components.");

                // CRUD
                laptops.AddCommand<LaptopAddCommand>("add").WithDescription("Add a new Laptop.");
                laptops.AddCommand<LaptopGetCommand>("list").WithDescription("List all Laptops.");
                laptops.AddCommand<LaptopGetByNameCommand>("get").WithDescription("Retrieve a Laptop by name.");
                laptops.AddCommand<LaptopDescribeCommand>("describe")
                    .WithDescription("Show detailed information about a Laptop.");
                laptops.AddCommand<LaptopSetCommand>("set").WithDescription("Update properties of a laptop.");
                laptops.AddCommand<LaptopDeleteCommand>("del").WithDescription("Delete a Laptop from the inventory.");

                laptops.AddCommand<LaptopRenameCommand>("rename")
                    .WithDescription("Rename a Laptop to a new name.");

                laptops.AddCommand<CloneResourceCommand<Laptop>>("clone")
                    .WithDescription("Copy a laptop under a new name.");

                laptops.AddCommand<LaptopReportCommand>("summary")
                    .WithDescription("Show a summarized hardware report for all Laptops.");
                laptops.AddCommand<LaptopTreeCommand>("tree")
                    .WithDescription("Display the dependency tree for a Laptop.");

                // CPU
                laptops.AddBranch("cpu", cpu => {
                    cpu.SetDescription("Manage CPUs attached to Laptops.");
                    cpu.AddCommand<LaptopCpuAddCommand>("add").WithDescription("Add a CPU to a Laptop.");
                    cpu.AddCommand<LaptopCpuSetCommand>("set").WithDescription("Update a Laptop CPU.");
                    cpu.AddCommand<LaptopCpuRemoveCommand>("del").WithDescription("Remove a CPU from a Laptop.");
                });

                // Drives
                laptops.AddBranch("drive", drive => {
                    drive.SetDescription("Manage storage drives attached to Laptops.");
                    drive.AddCommand<LaptopDriveAddCommand>("add").WithDescription("Add a drive to a Laptop.");
                    drive.AddCommand<LaptopDriveSetCommand>("set").WithDescription("Update a Laptop drive.");
                    drive.AddCommand<LaptopDriveRemoveCommand>("del").WithDescription("Remove a drive from a Laptop.");
                });

                // GPUs
                laptops.AddBranch("gpu", gpu => {
                    gpu.SetDescription("Manage GPUs attached to Laptops.");
                    gpu.AddCommand<LaptopGpuAddCommand>("add").WithDescription("Add a GPU to a Laptop.");
                    gpu.AddCommand<LaptopGpuSetCommand>("set").WithDescription("Update a Laptop GPU.");
                    gpu.AddCommand<LaptopGpuRemoveCommand>("del").WithDescription("Remove a GPU from a Laptop.");
                });

                // NICs
                laptops.AddBranch("nic", nic => {
                    nic.SetDescription("Manage network interface cards (NICs) for Laptops.");
                    nic.AddCommand<LaptopNicAddCommand>("add").WithDescription("Add a NIC to a Laptop.");
                    nic.AddCommand<LaptopNicSetCommand>("set").WithDescription("Update a Laptop NIC.");
                    nic.AddCommand<LaptopNicRemoveCommand>("del").WithDescription("Remove a NIC from a Laptop.");
                });

                laptops.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a laptop.");
                    label.AddCommand<LaptopLabelAddCommand>("add").WithDescription("Add a label to a laptop.");
                    label.AddCommand<LaptopLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a laptop.");
                });

                laptops.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a laptop.");
                    tag.AddCommand<TagAddCommand<Laptop>>("add").WithDescription("Add a tag to a laptop.");
                    tag.AddCommand<TagRemoveCommand<Laptop>>("remove")
                        .WithDescription("Remove a tag from a laptop.");
                });
            });

            // ----------------------------
            // Services
            // ----------------------------
            config.AddBranch("services", service => {
                service.SetDescription("Manage services and their configurations.");

                service.AddCommand<ServiceReportCommand>("summary")
                    .WithDescription("Show a summary report for all services.");

                service.AddCommand<ServiceAddCommand>("add").WithDescription("Add a new service.");

                service.AddCommand<ServiceGetCommand>("list").WithDescription("List all services.");

                service.AddCommand<ServiceGetByNameCommand>("get").WithDescription("Retrieve a service by name.");

                service.AddCommand<ServiceDescribeCommand>("describe")
                    .WithDescription("Show detailed information about a service.");

                service.AddCommand<ServiceSetCommand>("set").WithDescription("Update properties of a service.");

                service.AddCommand<ServiceDeleteCommand>("del").WithDescription("Delete a service.");

                service.AddCommand<ServiceRenameCommand>("rename")
                    .WithDescription("Rename a service to a new name.");

                service.AddCommand<CloneResourceCommand<Service>>("clone")
                    .WithDescription("Copy a service under a new name.");

                service.AddCommand<ServiceSubnetsCommand>("subnets")
                    .WithDescription("List subnets associated with a service, optionally filtered by CIDR.");

                service.AddBranch("label", label => {
                    label.SetDescription("Manage labels on a service.");
                    label.AddCommand<ServiceLabelAddCommand>("add").WithDescription("Add a label to a service.");
                    label.AddCommand<ServiceLabelRemoveCommand>("remove")
                        .WithDescription("Remove a label from a service.");
                });

                service.AddBranch("tag", tag => {
                    tag.SetDescription("Manage tags on a service.");
                    tag.AddCommand<TagAddCommand<Service>>("add").WithDescription("Add a tag to a service.");
                    tag.AddCommand<TagRemoveCommand<Service>>("remove")
                        .WithDescription("Remove a tag from a service.");
                });
            });

            // ----------------------------
            // Ansible
            // ----------------------------
            config.AddBranch("discover", discover => {
                discover.SetDescription("Read infrastructure and emit it as RackPeek YAML.");

                discover.AddCommand<DiscoverSystemCommand>("system")
                    .WithDescription("Inspect this machine and emit it as a System resource.")
                    .WithExample("discover", "system")
                    .WithExample("discover", "system", "--name", "nas01", "--push");

                discover.AddCommand<DiscoverDockerCommand>("docker")
                    .WithDescription("Read the Docker API and emit each published container as a Service on this host's System.")
                    .WithExample("discover", "docker")
                    .WithExample("discover", "docker", "--push");

                discover.AddCommand<DiscoverProxmoxCommand>("proxmox")
                    .WithDescription("Read a Proxmox cluster and emit its nodes and guests as Systems.")
                    .WithExample("discover", "proxmox", "--host", "https://pve.lan:8006", "--insecure")
                    .WithExample("discover", "proxmox", "--host", "pve.lan", "--push");

                discover.AddCommand<DiscoverOpnsenseCommand>("opnsense")
                    .WithDescription("Read an OPNsense firewall's neighbour table and emit every machine on it.")
                    .WithExample("discover", "opnsense", "--host", "https://firewall.lan", "--insecure")
                    .WithExample("discover", "opnsense", "--host", "firewall.lan", "--push");

                discover.AddCommand<DiscoverNetworkCommand>("network")
                    .WithDescription("Sweep a subnet and emit every answering host as a System resource.")
                    .WithExample("discover", "network")
                    .WithExample("discover", "network", "--cidr", "192.168.1.0/24")
                    .WithExample("discover", "network", "--cidr", "10.0.0.0/24", "--ports", "22,80,443", "--push");
            });

            config.AddBranch("ansible", ansible => {
                ansible.SetDescription("Generate and manage Ansible inventory.");

                ansible.AddCommand<GenerateAnsibleInventoryCommand>("inventory")
                    .WithDescription("Generate an Ansible inventory.");
            });

            config.AddBranch("ssh", ssh => {
                ssh.SetDescription("Generate SSH configuration from infrastructure.");

                ssh.AddCommand<GenerateSshConfigCommand>("export")
                    .WithDescription("Generate an SSH config file.");
            });

            config.AddBranch("hosts", hosts => {
                hosts.SetDescription("Generate a hosts file from infrastructure.");

                hosts.AddCommand<GenerateHostsFileCommand>("export")
                    .WithDescription("Generate a /etc/hosts compatible file.");
            });

            // ----------------------------
            // Graph / visualisation
            // ----------------------------
            config.AddBranch("graph", graph => {
                graph.SetDescription("Render inventory as graph diagrams.");

                graph.AddCommand<GraphTopologyCommand>("topology")
                    .WithDescription("Emit a Mermaid flowchart of the physical topology (hardware + connections).");

                graph.AddCommand<GraphLogicalCommand>("logical")
                    .WithDescription("Emit a Mermaid flowchart of services & systems grouped by subnet and host.");
            });

            // ----------------------------
            // Tags discovery
            // ----------------------------
            config.AddBranch("tags", tags => {
                tags.SetDescription("Discover tags across resources.");

                tags.AddCommand<TagsListCommand>("list")
                    .WithDescription("List all tags in use with usage counts.");

                tags.AddCommand<TagsShowCommand>("show")
                    .WithDescription("List resources carrying a specific tag.");
            });

            config.AddBranch("connections", connections => {
                connections.SetDescription("Manage physical or logical port connections.");

                connections.AddCommand<ConnectionAddCommand>("add")
                    .WithDescription("Create a connection between two ports.");

                connections.AddCommand<ConnectionRemoveCommand>("remove")
                    .WithDescription("Remove the connection from a specific port.");
            });
        });
    }

    private static int HandleException(Exception ex, ITypeResolver? arg2) {
        switch (ex) {
            case ValidationException ve:
                AnsiConsole.MarkupLine($"[yellow]Validation error:[/] {ve.Message}");
                return 2;

            case ConflictException ce:
                AnsiConsole.MarkupLine($"[red]Conflict:[/] {ce.Message}");
                return 3;

            case NotFoundException ne:
                AnsiConsole.MarkupLine($"[red]Not found:[/] {ne.Message}");
                return 4;

            case ConfigLoadException cle:
                AnsiConsole.MarkupLine($"[red]Config error:[/] {Markup.Escape(cle.Message)}");
                return 5;

            case CommandParseException pe:
                if (_showingHelp) return 1; // suppress errors during help lookup
                AnsiConsole.MarkupLine($"[red]Invalid command:[/] {pe.Message}");
                if (pe.Pretty != null) AnsiConsole.Write(pe.Pretty);
                ShowContextualHelp();
                return 1;

            case CommandRuntimeException re:
                if (_showingHelp) return 1;
                AnsiConsole.MarkupLine($"[red]Error:[/] {re.Message}");
                if (re.Pretty != null) AnsiConsole.Write(re.Pretty);
                ShowContextualHelp();
                return 1;

            default:
                AnsiConsole.MarkupLine("[red]Unexpected error occurred.[/]");
                AnsiConsole.WriteException(ex, ExceptionFormats.ShortenEverything);
                return 99;
        }
    }

    private static void ShowContextualHelp() {
        if (_lastArgs == null || _app == null || _showingHelp) return;

        _showingHelp = true;
        try {
            // Extract command path (args before any --flags)
            var commandPath = _lastArgs.TakeWhile(a => !a.StartsWith('-')).ToList();

            // Try progressively shorter command paths until --help succeeds
            while (commandPath.Count > 0) {
                var helpArgs = commandPath.Append("--help").ToArray();
                AnsiConsole.WriteLine();
                var result = _app.Run(helpArgs);
                if (result == 0) return;
                commandPath.RemoveAt(commandPath.Count - 1);
            }
        }
        finally {
            _showingHelp = false;
        }
    }
}
