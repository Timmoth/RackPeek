using RackPeek.Domain.Persistence;

namespace RackPeek.Domain.Resources.Racks;

public record RackReport(
    IReadOnlyList<RackRow> Racks
);

public record RackRow(
    string Name,
    int TotalU,
    string Location
);

public class RackReportUseCase(IResourceCollection repository) : IUseCase {
    public async Task<RackReport> ExecuteAsync() {
        IReadOnlyList<Rack> racks = await repository.GetAllOfTypeAsync<Rack>();

        var rows = racks.Select(r => new RackRow(
            r.Name,
            r.TotalU,
            r.Location ?? ""
        )).ToList();

        return new RackReport(rows);
    }
}
