using RackPeek.Domain.Helpers;
using RackPeek.Domain.Persistence;
using RackPeek.Domain.Resources.Racks;
using RackPeek.Domain.Resources.SubResources;

namespace RackPeek.Domain.UseCases.RackPlacements;

/// <summary>
///     Places (or re-places) any resource in a rack. Deliberately kind-agnostic rather
///     than one generic use-case per resource kind like <see cref="AddResourceUseCase{T}" />
///     — "which kinds can be rack-mounted" is not a closed set (a server, a patch panel,
///     an access point, even a <c>System</c> describing a blade all plausibly want one),
///     and a device can share its U slot with others, so there is nothing kind-specific
///     to validate beyond "the rack exists and the slot fits inside it".
/// </summary>
public class SetRackPlacementUseCase(IResourceCollection repository) : IUseCase {
    public async Task ExecuteAsync(string name, string rackName, int startU, int uHeight) {
        name = Normalize.HardwareName(name);
        ThrowIfInvalid.ResourceName(name);
        rackName = Normalize.HardwareName(rackName);
        ThrowIfInvalid.ResourceName(rackName);

        if (startU <= 0)
            throw new InvalidOperationException("startU must be a positive integer.");

        if (uHeight <= 0)
            throw new InvalidOperationException("uHeight must be a positive integer.");

        var resource = await repository.GetByNameAsync(name)
                       ?? throw new NotFoundException($"Resource '{name}' not found.");

        var rack = await repository.GetByNameAsync<Rack>(rackName)
                   ?? throw new NotFoundException($"Rack '{rackName}' not found.");

        if (startU + uHeight - 1 > rack.TotalU)
            throw new InvalidOperationException(
                $"'{name}' (U{startU}-U{startU + uHeight - 1}) does not fit in rack '{rackName}' ({rack.TotalU}U).");

        resource.RackPlacement = new RackPlacement {
            Rack = rack.Name,
            StartU = startU,
            UHeight = uHeight
        };

        await repository.UpdateAsync(resource);
    }
}
