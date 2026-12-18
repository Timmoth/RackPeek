using RackPeek.Domain.Helpers;
using RackPeek.Domain.Persistence;

namespace RackPeek.Domain.UseCases.RackPlacements;

public class ClearRackPlacementUseCase(IResourceCollection repository) : IUseCase {
    public async Task ExecuteAsync(string name) {
        name = Normalize.HardwareName(name);
        ThrowIfInvalid.ResourceName(name);

        var resource = await repository.GetByNameAsync(name)
                       ?? throw new NotFoundException($"Resource '{name}' not found.");

        resource.RackPlacement = null;

        await repository.UpdateAsync(resource);
    }
}
