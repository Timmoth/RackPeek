using RackPeek.Domain.Helpers;
using RackPeek.Domain.Persistence;

namespace RackPeek.Domain.Resources.PatchPanels;

public record PatchPanelHardwareReport(
    IReadOnlyList<PatchPanelHardwareRow> PatchPanels
);

public record PatchPanelHardwareRow(
    string Name,
    string Model,
    string PortSummary
);

public class PatchPanelHardwareReportUseCase(IResourceCollection repository) : IUseCase {
    public async Task<PatchPanelHardwareReport> ExecuteAsync() {
        IReadOnlyList<PatchPanel> patchPanels = await repository.GetAllOfTypeAsync<PatchPanel>();

        var rows = patchPanels.Select(p => new PatchPanelHardwareRow(
            p.Name,
            p.Model ?? "Unknown",
            PortSummaries.Describe(p.Ports)
        )).ToList();

        return new PatchPanelHardwareReport(rows);
    }
}
