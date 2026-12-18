using RackPeek.Domain.Helpers;
using RackPeek.Domain.Persistence;

namespace RackPeek.Domain.Resources.Racks;

public record RackDescription(
    string Name,
    int TotalU,
    string? Location,
    IReadOnlyList<string> Occupants,
    Dictionary<string, string> Labels
);

public class DescribeRackUseCase(IResourceCollection repository) : IUseCase {
    public async Task<RackDescription> ExecuteAsync(string name) {
        name = Normalize.HardwareName(name);
        ThrowIfInvalid.ResourceName(name);

        var rack = await repository.GetByNameAsync(name) as Rack;
        if (rack == null)
            throw new NotFoundException($"Rack '{name}' not found.");

        (IReadOnlyList<Resource> resources, _) = await repository.GetInventorySnapshotAsync();

        var occupants = resources
            .Where(r => r.RackPlacement != null
                        && string.Equals(r.RackPlacement.Rack, rack.Name, StringComparison.OrdinalIgnoreCase))
            .OrderBy(r => r.RackPlacement!.StartU)
            .Select(r => $"{r.Name} (U{r.RackPlacement!.StartU}-U{r.RackPlacement!.StartU + r.RackPlacement!.UHeight - 1})")
            .ToList();

        return new RackDescription(
            rack.Name,
            rack.TotalU,
            rack.Location,
            occupants,
            rack.Labels
        );
    }
}
