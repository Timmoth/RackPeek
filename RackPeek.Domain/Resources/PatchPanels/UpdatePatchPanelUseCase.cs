using RackPeek.Domain.Helpers;
using RackPeek.Domain.Persistence;

namespace RackPeek.Domain.Resources.PatchPanels;

public class UpdatePatchPanelUseCase(IResourceCollection repository) : IUseCase {
    public async Task ExecuteAsync(
        string name,
        string? model = null,
        string? notes = null
    ) {
        name = Normalize.HardwareName(name);
        ThrowIfInvalid.ResourceName(name);

        var patchPanel = await repository.GetByNameAsync(name) as PatchPanel;
        if (patchPanel == null)
            throw new InvalidOperationException($"Patch panel '{name}' not found.");

        if (!string.IsNullOrWhiteSpace(model))
            patchPanel.Model = model;

        if (notes != null) patchPanel.Notes = notes;
        await repository.UpdateAsync(patchPanel);
    }
}
