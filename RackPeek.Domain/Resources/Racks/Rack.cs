namespace RackPeek.Domain.Resources.Racks;

/// <summary>
///     A physical rack enclosure. Not itself "Hardware" — nothing runs on a rack the
///     way a <see cref="Resources.SystemResources.SystemResource" /> runs on a server —
///     it is a location that other resources reference through their
///     <see cref="Resources.SubResources.RackPlacement" />.
/// </summary>
public class Rack : Resource {
    public const string KindLabel = "Rack";
    public const int DefaultTotalU = 42;

    public int TotalU { get; set; } = DefaultTotalU;
    public string? Location { get; set; }
}
