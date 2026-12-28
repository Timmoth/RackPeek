import '../models/inventory.dart';
import '../models/inventory_change.dart';

const _physicalSetup =
    "%%{init: {'layout': 'elk', 'flowchart': {'curve': 'step', 'nodeSpacing': 60, 'rankSpacing': 80, 'padding': 20, 'subGraphTitleMargin': {'top': 12, 'bottom': 12}}, 'elk': {'algorithm': 'layered', 'aspectRatio': 0.5, 'layered.wrapping.strategy': 'MULTI_EDGE', 'layered.nodePlacement.strategy': 'BRANDES_KOEPF'}, 'themeVariables': {'edgeLabelBackground': 'transparent', 'clusterBkg': 'transparent', 'clusterBorder': '#3f3f46'}}}%%";

const _logicalSetup =
    "%%{init: {'layout': 'elk', 'flowchart': {'curve': 'step', 'nodeSpacing': 10, 'rankSpacing': 10, 'padding': 0, 'htmlLabels': true, 'subGraphTitleMargin': {'top': 0, 'bottom': 0}, 'titleTopMargin': 0}, 'securityLevel': 'loose', 'elk': {'algorithm': 'layered', 'padding': '[top=0,bottom=4,left=6,right=6]', 'spacing.nodeNode': 8, 'spacing.nodeNodeBetweenLayers': 8, 'spacing.componentComponent': 6, 'layered.spacing.nodeNodeBetweenLayers': 8, 'nodeLabels.placement': '[H_CENTER, V_TOP, INSIDE]'}, 'themeVariables': {'edgeLabelBackground': 'transparent', 'clusterBkg': 'transparent', 'clusterBorder': '#3f3f46'}}}%%";

const _styles = '''
    classDef rpknode fill:#1f2937,stroke:#52525b,color:#e5e7eb,stroke-width:1px,stroke-dasharray:3 3
    classDef rpkgroup fill:none,stroke:#3f3f46,color:#a1a1aa,stroke-width:1px,stroke-dasharray:3 3
''';

const _shapes = {
  'firewall': ('{{"', '"}}'),
  'router': ('(["', '"])'),
  'switch': ('[["', '"]]'),
  'server': ('[("', '")]'),
  'accesspoint': ('(("', '"))'),
  'ups': ('{"', '"}'),
  'desktop': ('("', '")'),
  'laptop': ('("', '")'),
  'hypervisor': ('(["', '"])'),
  'vm': ('("', '")'),
  'container': ('{{"', '"}}'),
};

/// Hardware and its port connections, or null when there is none.
///
/// The text matches the server's `MermaidSerialiser`, so a diagram looks the
/// same in the app and in the web UI. The exception is names and labels with
/// special characters, which the server writes in a way Mermaid cannot read.
String? physicalMermaid(InventoryDocument document) {
  final hardware = document.resources.where((r) => r.isHardware).toList();
  if (hardware.isEmpty) return null;
  _sort<Resource>(hardware, [
    (a, b) => _ignoringCase(a.kind, b.kind),
    (a, b) => _ignoringCase(a.name, b.name),
  ]);

  final ids = _safeIds(hardware.map((r) => r.name));
  final out = StringBuffer()
    ..writeln(_physicalSetup)
    ..writeln('flowchart TD')
    ..writeln(_styles);

  for (final resource in hardware) {
    final kind = resource.kind.toLowerCase();
    final label = '${_escape(resource.name)}<br/>${_escape(kind)}';
    out.writeln('    ${_node(ids[_key(resource.name)]!, kind, label)}');
  }

  final connections = document.connections
      .where(
        (c) =>
            ids.containsKey(_key(c.a.resource)) &&
            ids.containsKey(_key(c.b.resource)),
      )
      .toList();
  if (connections.isEmpty) return out.toString();

  out.writeln();
  for (final connection in connections) {
    final label = _connectionLabel(document, connection);
    final line = label == null ? '---' : '---|"${_escape(label)}"|';
    final from = ids[_key(connection.a.resource)];
    final to = ids[_key(connection.b.resource)];
    out.writeln('    $from $line $to');
  }
  out
    ..writeln()
    ..writeln(
      '    linkStyle default stroke:#52525b,stroke-width:1.25px,'
      'stroke-dasharray:4 4,fill:none',
    );
  return out.toString();
}

/// Systems and their services, grouped by subnet and hardware, or null when no
/// system has an address.
String? logicalMermaid(InventoryDocument document) {
  final hosts = [
    for (final system in document.resources.where((r) => r.kind == 'System'))
      ?_Host.of(document, system),
  ];
  if (hosts.isEmpty) return null;

  final ordered = [...hosts];
  _sort<_Host>(ordered, [
    (a, b) => a.subnet.compareTo(b.subnet),
    (a, b) => _ignoringCase(a.hardware ?? '', b.hardware ?? ''),
    (a, b) => b.services.length.compareTo(a.services.length),
    (a, b) => _ignoringCase(a.system.name, b.system.name),
  ]);
  final ids = _safeIds(ordered.map((h) => h.system.name));

  final out = StringBuffer()
    ..writeln(_logicalSetup)
    ..writeln('flowchart TD')
    ..writeln(_styles)
    ..writeln('    classDef rpkrow fill:none,stroke:none,color:transparent')
    ..writeln();
  final chains = <List<String>>[];
  final groupIds = <String>[];
  final rowIds = <String>[];

  void writeHosts(String groupId, Iterable<_Host> members, String pad) {
    String card(_Host host) =>
        _node(ids[_key(host.system.name)]!, host.shape, host.card());
    final chain = <String>[];
    final large = members.where((h) => h.services.length > 1);
    final small = members.where((h) => h.services.length <= 1).toList();

    for (final host in large) {
      out.writeln('$pad${card(host)}');
      chain.add(ids[_key(host.system.name)]!);
    }
    for (var start = 0; start < small.length; start += 4) {
      final row = small.skip(start).take(4).toList();
      final rowNodes = [for (final host in row) ids[_key(host.system.name)]!];
      if (row.length == 1) {
        out.writeln('$pad${card(row.single)}');
        chain.add(rowNodes.single);
        continue;
      }
      final rowId = '${groupId}__srow${start ~/ 4}';
      rowIds.add(rowId);
      chain.add(rowId);
      out
        ..writeln('${pad}subgraph $rowId [" "]')
        ..writeln('$pad    direction LR');
      for (final host in row) {
        out.writeln('$pad    ${card(host)}');
      }
      out
        ..writeln('${pad}end')
        ..writeln('$pad${rowNodes.join(' ~~~ ')}');
    }
    chains.add(chain);
  }

  final subnets = {for (final host in ordered) host.subnet};
  for (final subnet in subnets) {
    final members = hosts.where((h) => h.subnet == subnet).toList();
    final subnetId = 'g_${_slug(subnet)}';
    final hardware = {for (final host in members) ?host.hardware}.toList();
    _sort<String>(hardware, [_ignoringCase]);
    final hardwareIds = [
      for (final name in hardware) '${subnetId}__${_slug(name)}',
    ];

    out.writeln('    subgraph $subnetId ["${_escape(subnet)}"]');
    for (final (index, name) in hardware.indexed) {
      out.writeln(
        '        subgraph ${hardwareIds[index]} ["${_escape(name)}"]',
      );
      writeHosts(
        hardwareIds[index],
        members.where((h) => h.hardware == name),
        '            ',
      );
      out.writeln('        end');
    }
    chains.add(hardwareIds);
    writeHosts(subnetId, members.where((h) => h.hardware == null), '        ');
    out.writeln('    end');
    groupIds.addAll([...hardwareIds, subnetId]);
  }
  chains.add([for (final subnet in subnets) 'g_${_slug(subnet)}']);

  final links = chains.where((chain) => chain.length > 1);
  if (links.isNotEmpty) out.writeln();
  for (final chain in links) {
    out.writeln('    ${chain.join(' ~~~ ')}');
  }
  out.writeln();
  for (final id in groupIds) {
    out.writeln('    class $id rpkgroup');
  }
  for (final id in rowIds) {
    out.writeln('    class $id rpkrow');
  }
  return out.toString();
}

class _Host {
  _Host(this.system, this.ip, this.subnet, this.hardware, this.services);

  final Resource system;
  final String ip;
  final String subnet;
  final String? hardware;
  final List<Resource> services;

  static _Host? of(InventoryDocument document, Resource system) {
    final lineage = _lineage(document, system);
    final ip = lineage
        .map((r) => r.kind == 'Service' ? r.network?.ip : r.ip)
        .where((ip) => ip != null && ip.isNotEmpty)
        .firstOrNull;
    final subnet = _subnet(ip);
    if (ip == null || subnet == null) return null;
    final services = document.resources
        .where(
          (r) =>
              r.kind == 'Service' &&
              r.runsOn.isNotEmpty &&
              sameName(r.runsOn.first, system.name),
        )
        .toList();
    _sort<Resource>(services, [(a, b) => _ignoringCase(a.name, b.name)]);
    final hardware = lineage.where((r) => r.isHardware).firstOrNull?.name;
    return _Host(system, ip, subnet, hardware, services);
  }

  String get shape => system.type?.trim().toLowerCase() ?? '';

  String card() {
    final out = StringBuffer()
      ..write(
        "<div style='text-align:left;font-family:system-ui;padding:4px 6px'>",
      )
      ..write("<div style='font-weight:600;font-size:14px'>")
      ..write(_escapeHtml(system.name))
      ..write(" - <span style='color:#9ca3af'>${_escapeHtml(ip)}</span></div>");
    if (services.isNotEmpty) {
      out
        ..write(
          "<hr style='border:none;border-top:1px dashed #52525b;margin:6px 0'>",
        )
        ..write("<table style='border-collapse:collapse;font-size:11px'>");
      for (var start = 0; start < services.length; start += 3) {
        out.write('<tr>');
        for (var index = start; index < start + 3; index++) {
          out.write(
            index < services.length ? _cell(services[index]) : '<td></td>',
          );
        }
        out.write('</tr>');
      }
      out.write('</table>');
    }
    out.write('</div>');
    return out.toString().replaceAll('"', '&quot;');
  }

  static String _cell(Resource service) {
    final port = service.network?.port;
    final detail = port == null
        ? ''
        : "<span style='color:#71717a'>:$port</span>";
    return "<td style='padding:2px 10px 2px 0;white-space:nowrap'>"
        "<span style='color:#e5e7eb'>${_escapeHtml(service.name)}</span>"
        '$detail</td>';
  }
}

/// The resource, then what it runs on, and so on up.
List<Resource> _lineage(InventoryDocument document, Resource resource) {
  final seen = <String>{};
  final result = <Resource>[];
  Resource? current = resource;
  while (current != null && seen.add(_key(current.name))) {
    result.add(current);
    final parent = current.runsOn.firstOrNull;
    current = parent == null ? null : document.byName(parent);
  }
  return result;
}

String? _subnet(String? ip) {
  final parts = (ip ?? '').split('.').map(int.tryParse).toList();
  final valid =
      parts.length == 4 && parts.every((p) => p != null && p >= 0 && p <= 255);
  return valid ? '${parts.take(3).join('.')}.0/24' : null;
}

String? _connectionLabel(InventoryDocument document, Connection connection) {
  final label = connection.label;
  if (label != null && label.trim().isNotEmpty) return label;

  String? port(PortReference reference) {
    final ports = document.byName(reference.resource)?.ports ?? const [];
    if (reference.portGroup < 0 || reference.portGroup >= ports.length) {
      return null;
    }
    final type = ports[reference.portGroup].type ?? '';
    return '${type.trim().isEmpty ? 'port' : type}${reference.portIndex}';
  }

  final a = port(connection.a);
  final b = port(connection.b);
  return a == null && b == null ? null : '${a ?? '?'} ↔ ${b ?? '?'}';
}

String _node(String id, String kind, String label) {
  final (open, close) = _shapes[kind] ?? ('["', '"]');
  return '$id$open$label$close:::rpknode';
}

Map<String, String> _safeIds(Iterable<String> names) {
  final taken = <String>{};
  final result = <String, String>{};
  for (final name in names) {
    final base = 'n_${name.isEmpty ? 'node' : _slug(name)}';
    var id = base;
    for (var counter = 2; !taken.add(id); counter++) {
      id = '${base}_$counter';
    }
    result[_key(name)] = id;
  }
  return result;
}

final _letterOrDigit = RegExp(r'[\p{L}\p{Nd}]', unicode: true);

String _slug(String value) => [
  for (final unit in value.codeUnits)
    _letterOrDigit.hasMatch(String.fromCharCode(unit))
        ? String.fromCharCode(unit).toLowerCase()
        : '_',
].join();

String _key(String name) => name.toLowerCase();

String _escape(String value) => _escapeHtml(value).replaceAll('"', '#quot;');

String _escapeHtml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

int _ignoringCase(String a, String b) =>
    a.toUpperCase().compareTo(b.toUpperCase());

void _sort<T>(List<T> items, List<Comparator<T>> comparators) {
  final positions = {for (final (index, item) in items.indexed) item: index};
  items.sort((a, b) {
    for (final compare in comparators) {
      final result = compare(a, b);
      if (result != 0) return result;
    }
    return positions[a]!.compareTo(positions[b]!);
  });
}
