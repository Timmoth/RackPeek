using RackPeek.Domain.Resources.Servers;
using RackPeek.Domain.Resources.SubResources;

namespace RackPeek.Domain.Resources.PatchPanels;

public class PatchPanel : Hardware.Hardware, IPortResource {
    public const string KindLabel = "PatchPanel";
    public string? Model { get; set; }
    public List<Port>? Ports { get; set; }
}
