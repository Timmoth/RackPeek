using RackPeek.Domain.Helpers;
using RackPeek.Domain.Persistence;

namespace RackPeek.Domain.Resources.Racks;

public class UpdateRackUseCase(IResourceCollection repository) : IUseCase {
    public async Task ExecuteAsync(
        string name,
        int? totalU = null,
        string? location = null,
        string? notes = null
    ) {
        name = Normalize.HardwareName(name);
        ThrowIfInvalid.ResourceName(name);

        var rack = await repository.GetByNameAsync(name) as Rack;
        if (rack == null)
            throw new InvalidOperationException($"Rack '{name}' not found.");

        if (totalU != null) {
            if (totalU <= 0)
                throw new InvalidOperationException("A rack's total U must be a positive integer.");

            rack.TotalU = totalU.Value;
        }

        if (location != null)
            rack.Location = location;

        if (notes != null) rack.Notes = notes;
        await repository.UpdateAsync(rack);
    }
}
