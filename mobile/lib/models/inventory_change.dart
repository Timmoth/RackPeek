import 'dart:convert';

import 'inventory.dart';

/// One edit made on this device. Changes are replayed over the last copy of the
/// server's inventory to show the current state, and sent in order when syncing.
sealed class InventoryChange {
  InventoryChange({this.error});

  /// Why the server last refused this change, or null when it is just waiting.
  String? error;

  /// Lower-case names of the resources this change is about.
  Set<String> get names;

  String describe();

  void applyTo(Map<String, dynamic> document);

  InventoryChange renamed(String from, String to) => this;

  InventoryChange withoutParent(String parent) => this;

  Map<String, dynamic> toJson();

  static InventoryChange fromJson(Map<String, dynamic> json) {
    final error = json['error'] as String?;
    return switch (json['op']) {
      'delete' => DeleteChange(json['name'] as String, error: error),
      'rename' => RenameChange(
        json['name'] as String,
        json['newName'] as String,
        error: error,
      ),
      'connect' => ConnectChange(
        Connection.fromJson(json['connection'] as Map<String, dynamic>),
        error: error,
      ),
      'disconnect' => DisconnectChange(
        Connection.fromJson(json['connection'] as Map<String, dynamic>),
        error: error,
      ),
      'edit' => EditChange(
        kind: json['kind'] as String,
        name: json['name'] as String,
        set: json['set'] as Map<String, dynamic>? ?? const {},
        clear: (json['clear'] as List<dynamic>? ?? const [])
            .map((path) => (path as List<dynamic>).cast<String>())
            .toList(),
        isNew: json['isNew'] as bool? ?? false,
        error: error,
      ),
      _ => EditChange.fromPatch(json),
    };
  }
}

/// Adds a resource, or changes some of its fields. [set] is merged field by
/// field; [clear] lists the paths of fields to empty.
class EditChange extends InventoryChange {
  EditChange({
    required this.kind,
    required this.name,
    Map<String, dynamic> set = const {},
    this.clear = const [],
    this.isNew = false,
    super.error,
  }) : set = copyJson(set);

  factory EditChange.fromPatch(
    Map<String, dynamic> patch, {
    bool isNew = false,
  }) => EditChange(
    kind: patch['kind'] as String? ?? '',
    name: patch['name'] as String? ?? '',
    set: {
      for (final entry in patch.entries)
        if (entry.key != 'kind' && entry.key != 'name') entry.key: entry.value,
    },
    isNew: isNew,
  );

  final String kind;
  final String name;
  final Map<String, dynamic> set;
  final List<List<String>> clear;
  final bool isNew;

  Map<String, dynamic> get patch => {'kind': kind, 'name': name, ...set};

  @override
  Set<String> get names => {name.toLowerCase()};

  @override
  String describe() => isNew ? 'Add $name' : 'Edit $name';

  @override
  void applyTo(Map<String, dynamic> document) {
    final resources = document['resources'] as List<dynamic>;
    final existing = findResource(document, name);
    if (existing == null) {
      resources.add(copyJson(patch));
    } else if (existing['kind'] != kind) {
      resources[resources.indexOf(existing)] = copyJson(patch);
    } else {
      mergeJson(existing, copyJson(set));
      clearIn(existing);
    }
  }

  void clearIn(Map<String, dynamic> resource) {
    for (final path in clear) {
      dynamic target = resource;
      for (final key in path.take(path.length - 1)) {
        target = target is Map ? target[key] : null;
      }
      if (target is Map) target.remove(path.last);
    }
  }

  EditChange mergedWith(EditChange later) {
    final merged = copyJson(set);
    for (final path in later.clear) {
      dynamic target = merged;
      for (final key in path.take(path.length - 1)) {
        target = target is Map ? target[key] : null;
      }
      if (target is Map) target.remove(path.last);
    }
    mergeJson(merged, copyJson(later.set));
    return EditChange(
      kind: kind,
      name: name,
      set: merged,
      clear: [
        for (final path in clear)
          if (!later._sets(path)) path,
        for (final path in later.clear)
          if (!clear.any((other) => other.join('\n') == path.join('\n'))) path,
      ],
      isNew: isNew,
    );
  }

  bool _sets(List<String> path) {
    dynamic target = set;
    for (final key in path) {
      if (target is! Map || !target.containsKey(key)) return false;
      target = target[key];
    }
    return true;
  }

  @override
  InventoryChange renamed(String from, String to) {
    final parents = set['runsOn'];
    final next = copyJson(set);
    if (parents is List) {
      next['runsOn'] = [
        for (final parent in parents) sameName('$parent', from) ? to : parent,
      ];
    }
    return EditChange(
      kind: kind,
      name: sameName(name, from) ? to : name,
      set: next,
      clear: clear,
      isNew: isNew,
      error: error,
    );
  }

  @override
  InventoryChange withoutParent(String parent) {
    final parents = set['runsOn'];
    if (parents is! List) return this;
    final next = copyJson(set);
    final kept = parents.where((p) => !sameName('$p', parent)).toList();
    kept.isEmpty ? next.remove('runsOn') : next['runsOn'] = kept;
    return EditChange(
      kind: kind,
      name: name,
      set: next,
      clear: clear,
      isNew: isNew,
      error: error,
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'op': 'edit',
    'kind': kind,
    'name': name,
    'set': set,
    if (clear.isNotEmpty) 'clear': clear,
    if (isNew) 'isNew': true,
    if (error != null) 'error': error,
  };
}

class DeleteChange extends InventoryChange {
  DeleteChange(this.name, {super.error});

  final String name;

  @override
  Set<String> get names => {name.toLowerCase()};

  @override
  String describe() => 'Delete $name';

  @override
  void applyTo(Map<String, dynamic> document) {
    (document['resources'] as List<dynamic>).removeWhere(
      (resource) => sameName('${resource['name']}', name),
    );
    for (final resource in document['resources'] as List<dynamic>) {
      final parents = resource['runsOn'];
      if (parents is List) {
        resource['runsOn'] = parents
            .where((parent) => !sameName('$parent', name))
            .toList();
      }
    }
    (document['connections'] as List<dynamic>).removeWhere(
      (connection) => Connection.fromJson(connection).involves(name),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'op': 'delete',
    'name': name,
    if (error != null) 'error': error,
  };
}

class RenameChange extends InventoryChange {
  RenameChange(this.name, this.newName, {super.error});

  final String name;
  final String newName;

  @override
  Set<String> get names => {name.toLowerCase(), newName.toLowerCase()};

  @override
  String describe() => 'Rename $name to $newName';

  @override
  void applyTo(Map<String, dynamic> document) {
    findResource(document, name)?['name'] = newName;
    for (final resource in document['resources'] as List<dynamic>) {
      final parents = resource['runsOn'];
      if (parents is List) {
        resource['runsOn'] = [
          for (final parent in parents)
            sameName('$parent', name) ? newName : parent,
        ];
      }
    }
    for (final connection in document['connections'] as List<dynamic>) {
      for (final end in ['a', 'b']) {
        if (sameName('${connection[end]['resource']}', name)) {
          connection[end]['resource'] = newName;
        }
      }
    }
  }

  @override
  Map<String, dynamic> toJson() => {
    'op': 'rename',
    'name': name,
    'newName': newName,
    if (error != null) 'error': error,
  };
}

/// Plugs two ports together. A port holds one connection, so anything already
/// plugged into either end is replaced, as on the server.
class ConnectChange extends InventoryChange {
  ConnectChange(this.connection, {super.error});

  final Connection connection;

  @override
  Set<String> get names => {
    connection.a.resource.toLowerCase(),
    connection.b.resource.toLowerCase(),
  };

  @override
  String describe() => 'Connect ${connection.describe()}';

  @override
  void applyTo(Map<String, dynamic> document) {
    final connections = document['connections'] as List<dynamic>;
    connections.removeWhere((json) {
      final existing = Connection.fromJson(json as Map<String, dynamic>);
      return existing.touches(connection.a) || existing.touches(connection.b);
    });
    connections.add(connection.toJson());
  }

  @override
  InventoryChange renamed(String from, String to) =>
      ConnectChange(connection.renamed(from, to), error: error);

  @override
  Map<String, dynamic> toJson() => {
    'op': 'connect',
    'connection': connection.toJson(),
    if (error != null) 'error': error,
  };
}

class DisconnectChange extends InventoryChange {
  DisconnectChange(this.connection, {super.error});

  final Connection connection;

  @override
  Set<String> get names => {
    connection.a.resource.toLowerCase(),
    connection.b.resource.toLowerCase(),
  };

  @override
  String describe() => 'Disconnect ${connection.describe()}';

  @override
  void applyTo(Map<String, dynamic> document) {
    (document['connections'] as List<dynamic>).removeWhere(
      (json) => Connection.fromJson(
        json as Map<String, dynamic>,
      ).touches(connection.a),
    );
  }

  @override
  InventoryChange renamed(String from, String to) =>
      DisconnectChange(connection.renamed(from, to), error: error);

  @override
  Map<String, dynamic> toJson() => {
    'op': 'disconnect',
    'connection': connection.toJson(),
    if (error != null) 'error': error,
  };
}

bool sameName(String a, String b) => a.toLowerCase() == b.toLowerCase();

Map<String, dynamic> copyJson(Map<dynamic, dynamic> source) =>
    Map<String, dynamic>.from(jsonDecode(jsonEncode(source)) as Map);

Map<String, dynamic>? findResource(Map<String, dynamic> document, String name) {
  for (final resource in document['resources'] as List<dynamic>? ?? const []) {
    if (sameName('${resource['name']}', name)) {
      return resource as Map<String, dynamic>;
    }
  }
  return null;
}

void mergeJson(Map<String, dynamic> target, Map<String, dynamic> patch) {
  for (final entry in patch.entries) {
    final current = target[entry.key];
    final value = entry.value;
    if (current is Map<String, dynamic> && value is Map<String, dynamic>) {
      mergeJson(current, value);
    } else {
      target[entry.key] = value;
    }
  }
}
