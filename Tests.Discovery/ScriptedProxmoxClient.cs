using RackPeek.Domain.Discovery;

namespace Tests.Discovery;

/// <summary>
///     A Proxmox endpoint with one node, pve01, whose QEMU guests, configs and agent
///     addresses are whatever a test scripts.
/// </summary>
internal sealed class ScriptedProxmoxClient : IProxmoxClient {
    public List<ProxmoxGuest> Guests { get; init; } = [];
    public Dictionary<int, ProxmoxGuestConfig> Configs { get; } = [];
    public Dictionary<int, List<ProxmoxGuestAddress>> Addresses { get; } = [];
    public List<int> AddressCalls { get; } = [];

    public string Endpoint => "https://pve.example.com:8006";

    public Task<string> GetIdentityScopeAsync(CancellationToken cancellationToken = default) =>
        Task.FromResult("example-cluster");

    public Task<IReadOnlyList<ProxmoxNode>> GetNodesAsync(CancellationToken cancellationToken = default) =>
        Task.FromResult<IReadOnlyList<ProxmoxNode>>([new ProxmoxNode { Name = "pve01" }]);

    public Task<ProxmoxNode> EnrichAsync(ProxmoxNode node, CancellationToken cancellationToken = default) =>
        Task.FromResult(node);

    public Task<IReadOnlyList<ProxmoxGuest>> GetGuestsAsync(
        string node,
        string endpoint,
        CancellationToken cancellationToken = default) =>
        Task.FromResult<IReadOnlyList<ProxmoxGuest>>(
            endpoint == ProxmoxApiClient.QemuEndpoint ? Guests : []);

    public Task<IReadOnlyList<ProxmoxDisk>> GetDisksAsync(
        string node,
        CancellationToken cancellationToken = default) =>
        Task.FromResult<IReadOnlyList<ProxmoxDisk>>([]);

    public Task<IReadOnlyList<ProxmoxGpu>> GetGpusAsync(
        string node,
        CancellationToken cancellationToken = default) =>
        Task.FromResult<IReadOnlyList<ProxmoxGpu>>([]);

    public Task<ProxmoxGuestConfig> GetGuestConfigAsync(
        string node,
        string endpoint,
        int vmId,
        CancellationToken cancellationToken = default) =>
        Task.FromResult(Configs.TryGetValue(vmId, out ProxmoxGuestConfig? config)
            ? config
            : new ProxmoxGuestConfig(null, null, [], []));

    public Task<IReadOnlyList<ProxmoxGuestAddress>> GetGuestAddressesAsync(
        string node,
        string endpoint,
        int vmId,
        CancellationToken cancellationToken = default) {
        AddressCalls.Add(vmId);

        return Task.FromResult<IReadOnlyList<ProxmoxGuestAddress>>(
            Addresses.TryGetValue(vmId, out List<ProxmoxGuestAddress>? found) ? found : []);
    }
}
