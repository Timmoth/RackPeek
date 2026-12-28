import 'inventory.dart';
import 'inventory_change.dart';

/// Connections refer to a port by position, so changing a resource's port
/// groups has to move or drop the connections plugged into them.
///
/// [origins] gives, for each new group, its old position, or null if it is new.
({List<InventoryChange> before, List<InventoryChange> after}) movedConnections(
  InventoryDocument document,
  String name,
  List<int?> origins,
  List<int> counts,
) {
  PortReference? moved(PortReference port) {
    if (!sameName(port.resource, name)) return port;
    final group = origins.indexOf(port.portGroup);
    if (group < 0 || port.portIndex >= counts[group]) return null;
    return PortReference(
      resource: port.resource,
      portGroup: group,
      portIndex: port.portIndex,
    );
  }

  final before = <InventoryChange>[];
  final after = <InventoryChange>[];
  for (final connection in document.connectionsFor(name)) {
    final a = moved(connection.a);
    final b = moved(connection.b);
    if (a != null &&
        b != null &&
        a.matches(connection.a) &&
        b.matches(connection.b)) {
      continue;
    }
    before.add(DisconnectChange(connection));
    if (a != null && b != null) {
      after.add(
        ConnectChange(
          Connection(
            a: a,
            b: b,
            label: connection.label,
            notes: connection.notes,
          ),
        ),
      );
    }
  }
  return (before: before, after: after);
}
