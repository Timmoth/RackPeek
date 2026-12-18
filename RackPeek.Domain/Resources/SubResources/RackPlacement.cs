namespace RackPeek.Domain.Resources.SubResources;

/// <summary>
///     Where a resource sits in a rack. Absent means the resource is not rack-mounted
///     (0U) — most homelab hardware (a Pi, a smart-hub bridge) never has one. Several
///     resources may share the same <see cref="Rack" />/<see cref="StartU" />: a 1U
///     organizer shelf commonly holds a handful of unrelated small devices that each
///     want to be their own resource, riding the same physical slot.
/// </summary>
public class RackPlacement {
    public string Rack { get; set; } = string.Empty;
    public int StartU { get; set; }
    public int UHeight { get; set; }
}
