import 'package:yaml/yaml.dart';

import '../models/inventory.dart';
import '../models/inventory_change.dart';

/// Writes the inventory as a RackPeek `config.yaml`.
String inventoryToYaml(InventoryDocument document) {
  final json = document.toJson();
  final out = StringBuffer();
  _writeMap(out, {
    'version': json['version'],
    'resources': json['resources'],
    if ((json['connections'] as List<dynamic>? ?? const []).isNotEmpty)
      'connections': json['connections'],
  }, 0);
  return out.toString();
}

bool _isEmpty(Object? value) =>
    value == null ||
    (value is List && value.isEmpty) ||
    (value is Map && value.values.every(_isEmpty));

void _writeMap(
  StringBuffer out,
  Map<dynamic, dynamic> map,
  int indent, {
  bool inList = false,
}) {
  var first = inList;
  for (final entry in map.entries) {
    final value = entry.value;
    if (_isEmpty(value) && entry.key != 'resources') continue;
    if (!first) out.write('  ' * indent);
    first = false;
    out.write('${_scalar(entry.key)}:');
    if (value is Map) {
      out.writeln();
      _writeMap(out, value, indent + 1);
    } else if (value is List) {
      if (value.isEmpty) {
        out.writeln(' []');
        continue;
      }
      out.writeln();
      for (final item in value) {
        if (item is Map && _isEmpty(item)) {
          out.writeln('${'  ' * indent}- {}');
          continue;
        }
        out.write('${'  ' * indent}- ');
        if (item is Map) {
          _writeMap(out, item, indent + 1, inList: true);
        } else {
          out.writeln(_scalar(item));
        }
      }
    } else {
      out.writeln(' ${_scalar(value)}');
    }
  }
}

final _plain = RegExp(r'^[A-Za-z][A-Za-z0-9_./+-]*$');
const _reserved = {'true', 'false', 'null', 'yes', 'no', 'on', 'off', 'y', 'n'};

String _scalar(Object? value) {
  if (value is num || value is bool) return '$value';
  final text = '$value';
  if (_plain.hasMatch(text) && !_reserved.contains(text.toLowerCase())) {
    return text;
  }
  return _quote(text);
}

String _quote(String text) {
  final out = StringBuffer('"');
  for (final unit in text.codeUnits) {
    switch (unit) {
      case 0x22:
        out.write(r'\"');
      case 0x5C:
        out.write(r'\\');
      case 0x0A:
        out.write(r'\n');
      case 0x0D:
        out.write(r'\r');
      case 0x09:
        out.write(r'\t');
      case < 0x20 || 0x7F || 0x85 || 0xA0 || 0x2028 || 0x2029 || 0xFEFF:
        out.write('\\u${unit.toRadixString(16).padLeft(4, '0')}');
      default:
        out.writeCharCode(unit);
    }
  }
  out.write('"');
  return out.toString();
}

class ImportException implements Exception {
  ImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// What importing a file would do. Importing adds and updates; it never removes.
class ImportPlan {
  ImportPlan({
    required this.changes,
    required this.added,
    required this.updated,
    required this.connections,
    required this.skipped,
  });

  final List<InventoryChange> changes;
  final int added;
  final int updated;
  final int connections;
  final List<String> skipped;
}

const _kinds = [
  'Server',
  'Switch',
  'Router',
  'Firewall',
  'AccessPoint',
  'Desktop',
  'Laptop',
  'Ups',
  'Other',
  'System',
  'Service',
];

const _numberKeys = {
  'cores', 'threads', 'mts', 'vram', 'va', 'port', 'count', 'size', 'speed', //
  'portGroup', 'portIndex', 'ram',
};

ImportPlan planImport(String text, InventoryDocument current) {
  final Object? parsed;
  try {
    parsed = _plainValue(loadYaml(text));
  } on YamlException {
    throw ImportException('This file is not valid YAML.');
  }
  if (parsed is! Map<String, dynamic> || parsed['resources'] is! List) {
    throw ImportException('This is not a RackPeek inventory file.');
  }
  final version = parsed['version'];
  if (version is int && version > InventoryDocument.currentVersion) {
    throw ImportException(
      'This file was made by a newer version of RackPeek. Update the app first.',
    );
  }
  if (version is! int || version < 3) {
    throw ImportException(
      'This file is from an older version of RackPeek. Open it with a current '
      'RackPeek server or command line first, then import it here.',
    );
  }

  final changes = <InventoryChange>[];
  final skipped = <String>[];
  final seen = <String>{};
  var added = 0;
  var updated = 0;

  for (final item in parsed['resources'] as List<dynamic>) {
    if (item is! Map<String, dynamic>) {
      skipped.add('An entry that is not a resource');
      continue;
    }
    final name = item['name']?.toString().trim() ?? '';
    final kind = _kinds
        .where((kind) => sameName(kind, '${item['kind']}'))
        .firstOrNull;
    if (name.isEmpty || name.length > 50) {
      skipped.add(
        name.isEmpty ? 'A resource with no name' : '$name: name is too long',
      );
      continue;
    }
    if (kind == null) {
      skipped.add('$name: unknown kind "${item['kind']}"');
      continue;
    }
    if (!seen.add(name.toLowerCase())) {
      skipped.add('$name: listed more than once');
      continue;
    }
    final existing = current.byName(name);
    if (existing != null && existing.kind != kind) {
      skipped.add('$name: already here as ${existing.kind}');
      continue;
    }
    final fields = {
      for (final entry in item.entries)
        if (entry.key != 'kind' &&
            entry.key != 'name' &&
            !_isEmpty(entry.value))
          entry.key: entry.key == 'runsOn' && entry.value is! List
              ? ['${entry.value}']
              : entry.value,
    };
    final change = EditChange(
      kind: kind,
      name: existing?.name ?? name,
      set: fields,
      isNew: existing == null,
    );
    try {
      Resource.fromJson(copyJson(change.patch));
    } on TypeError {
      skipped.add('$name: some values could not be read');
      continue;
    }
    if (existing == null) {
      added++;
    } else if (_sameDocument(current, current.withChanges([change]))) {
      continue;
    } else {
      updated++;
    }
    changes.add(change);
  }

  final result = current.withChanges(changes);
  final connected = <ConnectChange>[];
  for (final item in parsed['connections'] as List<dynamic>? ?? const []) {
    try {
      final connection = Connection.fromJson(item as Map<String, dynamic>);
      if (current.connections.any(
        (existing) =>
            existing.touches(connection.a) &&
            existing.touches(connection.b) &&
            existing.label == connection.label,
      )) {
        continue;
      }
      if (!result.hasPort(connection.a) ||
          !result.hasPort(connection.b) ||
          connection.a.matches(connection.b)) {
        skipped.add('${connection.describe()}: port not found');
        continue;
      }
      connected.add(ConnectChange(connection));
    } on TypeError {
      skipped.add('A connection that could not be read');
    }
  }

  return ImportPlan(
    changes: [...changes, ...connected],
    added: added,
    updated: updated,
    connections: connected.length,
    skipped: skipped,
  );
}

bool _sameDocument(InventoryDocument a, InventoryDocument b) =>
    inventoryToYaml(a) == inventoryToYaml(b);

Object? _plainValue(Object? value, [String? key]) => switch (value) {
  Map() => <String, dynamic>{
    for (final entry in value.entries)
      '${entry.key}': _plainValue(
        entry.value,
        key == 'labels' ? 'label' : '${entry.key}',
      ),
  },
  List() => [for (final item in value) _plainValue(item, key)],
  num() when key != 'version' && !_numberKeys.contains(key) => '$value',
  bool()
      when const {'label', 'tags', 'name', 'runsOn', 'notes'}.contains(key) =>
    '$value',
  _ => value,
};
