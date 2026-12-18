namespace RackPeek.Domain.Resources.Connections;

public class Connection {
    public PortReference A { get; set; } = null!;

    public PortReference B { get; set; } = null!;

    public string? Label { get; set; }

    public string? Notes { get; set; }
}

public class PortReference {
    public string Resource { get; set; } = null!;
    public int PortGroup { get; set; }
    public int PortIndex { get; set; }

    /// <summary>
    ///     Resource names are identities compared without regard to case, so a hand-edited
    ///     or imported endpoint spelled <c>srv01</c> still refers to <c>Srv01</c>.
    /// </summary>
    public bool Matches(PortReference other) =>
        Resource.Equals(other.Resource, StringComparison.OrdinalIgnoreCase)
        && PortGroup == other.PortGroup
        && PortIndex == other.PortIndex;
}
