using RackPeek.Domain.Resources.Services;

namespace RackPeek.Domain.Persistence;

public class ServiceRepository(IResourceCollection resources) : IServiceRepository {
    public Task<int> GetCountAsync() => Task.FromResult(resources.ServiceResources.Count);

    public Task<int> GetIpAddressCountAsync() {
        // A service without its own IP uses its system's, as the service card shows.
        var count = resources.ServiceResources
            .Select(EffectiveIp)
            .Where(ip => !string.IsNullOrWhiteSpace(ip))
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .Count();
        return Task.FromResult(count);
    }

    private string? EffectiveIp(Service service) {
        if (!string.IsNullOrWhiteSpace(service.Network?.Ip))
            return service.Network.Ip;

        return service.RunsOn.Count == 1
            ? resources.SystemResources
                .FirstOrDefault(s => string.Equals(s.Name, service.RunsOn[0], StringComparison.OrdinalIgnoreCase))?.Ip
            : null;
    }


    public Task<IReadOnlyList<Service>> GetAllAsync() => Task.FromResult(resources.ServiceResources);

    public Task<Service?> GetByNameAsync(string name) => Task.FromResult(resources.GetByName(name) as Service);

    public async Task AddAsync(Service service) {
        if (resources.ServiceResources.Any(r =>
                r.Name.Equals(service.Name, StringComparison.OrdinalIgnoreCase)))
            throw new InvalidOperationException(
                $"Service with name '{service.Name}' already exists.");

        await resources.AddAsync(service);
    }

    public async Task UpdateAsync(Service service) {
        Service? existing = resources.ServiceResources
            .FirstOrDefault(r => r.Name.Equals(service.Name, StringComparison.OrdinalIgnoreCase));

        if (existing == null)
            throw new InvalidOperationException($"Service '{service.Name}' not found.");

        await resources.UpdateAsync(service);
    }

    public async Task DeleteAsync(string name) {
        Service? existing = resources.ServiceResources
            .FirstOrDefault(r => r.Name.Equals(name, StringComparison.OrdinalIgnoreCase));

        if (existing == null)
            throw new InvalidOperationException($"Service '{name}' not found.");

        await resources.DeleteAsync(name);
    }
}
