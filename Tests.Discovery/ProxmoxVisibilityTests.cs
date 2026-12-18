using RackPeek.Domain.Discovery;

namespace Tests.Discovery;

/// <summary>
///     Proxmox answers a token that may not see a guest with an empty list, not an error.
///     A privilege-separated token (the default) has no permissions of its own, so a
///     discovery run reported its nodes, said nothing about guests, and looked complete
///     (#358). Seeing a node but none of its guests is worth saying out loud.
/// </summary>
public class ProxmoxVisibilityTests {
    [Fact]
    public async Task Nodes_without_any_visible_guests_produce_a_warning_that_names_the_token_permission() {
        var client = new ScriptedProxmoxClient();

        ProxmoxReadResult result = await ProxmoxDiscovery.ReadAsync(client);

        var warning = Assert.Single(result.Warnings);
        Assert.Contains("no guests", warning, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("Privilege Separation", warning);
        Assert.Contains("PVEAuditor", warning);
    }

    [Fact]
    public async Task Visible_guests_produce_no_warning() {
        var client = new ScriptedProxmoxClient {
            Guests = [new ProxmoxGuest { VmId = 100, Node = "pve01", Name = "web", Type = "vm", Status = "running" }]
        };

        ProxmoxReadResult result = await ProxmoxDiscovery.ReadAsync(client);

        Assert.Empty(result.Warnings);
    }
}
