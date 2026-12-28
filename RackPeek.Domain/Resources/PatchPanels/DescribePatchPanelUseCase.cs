using RackPeek.Domain.Helpers;
using RackPeek.Domain.Persistence;

namespace RackPeek.Domain.Resources.PatchPanels;

public record PatchPanelDescription(
    string Name,
    string? Model,
    string PortSummary,
    Dictionary<string, string> Labels
);

public class DescribePatchPanelUseCase(IResourceCollection repository) : IUseCase {
    public async Task<PatchPanelDescription> ExecuteAsync(string name) {
        name = Normalize.HardwareName(name);
        ThrowIfInvalid.ResourceName(name);

        var patchPanel = await repository.GetByNameAsync(name) as PatchPanel;
        if (patchPanel == null)
            throw new NotFoundException($"Patch panel '{name}' not found.");

        return new PatchPanelDescription(
            patchPanel.Name,
            patchPanel.Model,
            PortSummaries.Describe(patchPanel.Ports),
            patchPanel.Labels
        );
    }
}
