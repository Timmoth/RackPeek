import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/api_client.dart';
import '../data/settings_store.dart';
import '../models/inventory.dart';
import '../models/inventory_change.dart';

/// Shows the last copy of the inventory with this device's edits applied, and
/// sends those edits to the configured server whenever it can be reached.
class InventoryStore extends ChangeNotifier {
  InventoryStore(this.api, {SettingsStore? settings})
    : settings = settings ?? SettingsStore();

  final RackPeekApi? api;
  final SettingsStore settings;

  InventoryDocument? document;
  Map<String, dynamic>? summary;
  Object? loadError;
  Object? connectionError;
  bool busy = false;
  bool isOnline = false;
  DateTime? lastSyncedAt;
  InventoryDocument? _base;
  bool _refreshing = false;
  bool _restored = false;
  bool _disposed = false;
  int _revision = 0;
  Future<void>? _restoring;
  Future<void>? _syncing;
  InventoryChange? _sending;
  Timer? _retryTimer;
  final List<InventoryChange> _pendingChanges = [];

  bool get loaded => document != null;
  bool get isLocalMode => api == null;
  bool get isRefreshing => _refreshing;
  List<InventoryChange> get pendingChanges =>
      List.unmodifiable(_pendingChanges);
  int get pendingChangeCount => _pendingChanges.length;
  bool get hasPendingChanges => _pendingChanges.isNotEmpty;
  int get rejectedChangeCount =>
      _pendingChanges.where((change) => change.error != null).length;
  bool get isUnauthorized {
    final error = connectionError;
    return error is ApiException && error.statusCode == 401;
  }

  /// Why [name] cannot be given to a resource, or null when it can.
  String? nameError(String name, {String? except}) {
    if (name.isEmpty) return 'A name is required.';
    if (name.length > 50) return 'Names are limited to 50 characters.';
    if ((except == null || !sameName(name, except)) &&
        document?.byName(name) != null) {
      return 'A resource named "$name" already exists.';
    }
    return null;
  }

  Future<void> refresh() async {
    await _restoreLocalState();
    if (api == null) {
      _show();
      return;
    }
    if (_refreshing) return;
    _refreshing = true;
    if (_base != null) _show();

    try {
      await _syncPendingChanges();
      InventoryDocument latest;
      int revision;
      do {
        revision = _revision;
        latest = await api!.getDocument();
      } while (revision != _revision && !_disposed);
      _base = latest;
      lastSyncedAt = DateTime.now();
      _connected();
      await _persistLocalState();
    } on ApiException catch (error) {
      _disconnected(error);
    } finally {
      _refreshing = false;
    }
    _show();
  }

  Future<void> applyPatch(Map<String, dynamic> patch) =>
      applyAll([EditChange.fromPatch(patch)]);

  Future<void> addResource(Map<String, dynamic> resource) =>
      applyAll([EditChange.fromPatch(resource, isNew: true)]);

  /// Copies everything except the discovery ID, which identifies one machine,
  /// and connections, because a port holds only one.
  Future<void> cloneResource(String name, String newName) => addResource(
    findResource(document!.toJson(), name)!
      ..remove('discoveryId')
      ..['name'] = newName,
  );

  Future<void> deleteResource(String name) => applyAll([DeleteChange(name)]);

  Future<void> renameResource(String name, String newName) =>
      applyAll([RenameChange(name, newName)]);

  Future<void> applyAll(List<InventoryChange> changes) async {
    await _restoreLocalState();
    _base ??= document ?? InventoryDocument.empty();
    changes.forEach(_enqueue);
    _revision++;
    busy = true;
    _show();
    await _persistLocalState();

    try {
      if (api != null) await _syncPendingChanges();
    } on ApiException catch (error) {
      _disconnected(error);
    } finally {
      busy = false;
      _show();
    }
  }

  /// Drops an edit that has not reached the server. Its effect disappears from
  /// the inventory shown here; the server is left alone.
  Future<void> discardChange(InventoryChange change) async {
    if (identical(change, _sending)) return;
    _pendingChanges.remove(change);
    _revision++;
    _show();
    await _persistLocalState();
  }

  void _enqueue(InventoryChange change) {
    if (change is DeleteChange && !_isOnServer(change.name)) {
      _forget(change.name);
      return;
    }
    if (change is RenameChange && !_isOnServer(change.name)) {
      for (var i = _pendingChanges.length - 1; i >= 0; i--) {
        final earlier = _pendingChanges[i];
        if (earlier is DeleteChange && sameName(earlier.name, change.name)) {
          break;
        }
        _pendingChanges[i] = earlier.renamed(change.name, change.newName);
      }
      return;
    }
    final last = _pendingChanges.lastOrNull;
    if (change is EditChange &&
        last is EditChange &&
        !identical(last, _sending) &&
        sameName(last.name, change.name) &&
        last.kind == change.kind) {
      _pendingChanges.last = last.mergedWith(change);
      return;
    }
    _pendingChanges.add(change);
  }

  /// Whether the server has, or may be about to have, a resource with this name
  /// once the queued changes ahead of it are sent.
  bool _isOnServer(String name) {
    final known = {
      for (final resource in _base?.resources ?? const [])
        resource.name.toLowerCase(),
      ...?_sending?.names,
    };
    for (final change in _pendingChanges) {
      switch (change) {
        case DeleteChange():
          known.remove(change.name.toLowerCase());
        case RenameChange():
          if (known.remove(change.name.toLowerCase())) {
            known.add(change.newName.toLowerCase());
          }
        default:
      }
    }
    return known.contains(name.toLowerCase());
  }

  /// Removes every trace of a resource that only ever existed on this device.
  void _forget(String name) {
    for (var i = _pendingChanges.length - 1; i >= 0; i--) {
      final change = _pendingChanges[i];
      if (change is DeleteChange && sameName(change.name, name)) return;
      if (change is! RenameChange &&
          change.names.contains(name.toLowerCase())) {
        _pendingChanges.removeAt(i);
      } else {
        _pendingChanges[i] = change.withoutParent(name);
      }
    }
  }

  Future<void> _restoreLocalState() {
    if (_restored) return Future<void>.value();
    return _restoring ??= _loadLocalState();
  }

  Future<void> _loadLocalState() async {
    final state = await settings.loadOfflineState();
    _restored = true;
    if (state == null) return;

    final savedDocument = state['document'];
    if (savedDocument is Map<String, dynamic>) {
      _base = InventoryDocument.fromJson(savedDocument);
    }
    _pendingChanges.addAll(readPendingChanges(state));
    lastSyncedAt = DateTime.tryParse('${state['lastSyncedAt']}');
  }

  static List<InventoryChange> readPendingChanges(
    Map<String, dynamic>? state,
  ) => [
    for (final change in state?['pendingChanges'] as List<dynamic>? ?? const [])
      InventoryChange.fromJson(change as Map<String, dynamic>),
  ];

  Future<void> _persistLocalState() => settings.saveOfflineState({
    'document': _base?.toJson(),
    'pendingChanges': [for (final change in _pendingChanges) change.toJson()],
    'lastSyncedAt': lastSyncedAt?.toIso8601String(),
  });

  Future<void> _syncPendingChanges() async {
    final running = _syncing;
    if (running != null) return running;
    if (_pendingChanges.isEmpty) return;
    final sync = _sendPendingChanges();
    _syncing = sync;
    try {
      await sync;
    } finally {
      _syncing = null;
    }
  }

  /// A refused change stays queued with its reason, along with later changes to
  /// the same resources; everything else still goes through.
  Future<void> _sendPendingChanges() async {
    final refused = <String>{};
    var index = 0;
    while (index < _pendingChanges.length && !_disposed) {
      final change = _pendingChanges[index];
      if (change.names.any(refused.contains)) {
        index++;
        continue;
      }
      _sending = change;
      try {
        await api!.send(change);
        _base = _base?.withChanges([change]);
        _pendingChanges.remove(change);
        _revision++;
      } on ApiException catch (error) {
        if (!error.isRejection) rethrow;
        change.error = error.message;
        refused.addAll(change.names);
      } finally {
        _sending = null;
      }
      index = _pendingChanges.indexWhere(
        (change) => !change.names.any(refused.contains),
      );
      if (index < 0) index = _pendingChanges.length;
      await _persistLocalState();
    }
    _connected();
  }

  void _connected() {
    isOnline = true;
    connectionError = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void _disconnected(Object error) {
    isOnline = false;
    connectionError = error;
    if (_disposed) return;
    _retryTimer ??= Timer.periodic(
      const Duration(seconds: 20),
      (_) => refresh(),
    );
  }

  void _show() {
    if (_disposed) return;
    loadError = null;
    document = (_base ??= document ?? InventoryDocument.empty()).withChanges(
      _pendingChanges,
    );
    summary = _buildSummary(document!);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    super.dispose();
  }

  static Map<String, dynamic> _buildSummary(InventoryDocument document) {
    final hardware = document.resources
        .where((resource) => resource.isHardware)
        .toList();
    final systems = document.resources
        .where((resource) => resource.kind == 'System')
        .toList();
    final services = document.resources
        .where((resource) => resource.kind == 'Service')
        .toList();
    final countBy = <String, int>{};
    for (final resource in hardware) {
      countBy.update(resource.kind, (count) => count + 1, ifAbsent: () => 1);
    }
    final systemsByType = <String, int>{};
    final systemsByOs = <String, int>{};
    for (final system in systems) {
      final type = system.type;
      if (type != null && type.isNotEmpty) {
        systemsByType.update(type, (count) => count + 1, ifAbsent: () => 1);
      }
      final os = system.os;
      if (os != null && os.isNotEmpty) {
        systemsByOs.update(os, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final tags = <String, int>{};
    final labels = <String, int>{};
    for (final resource in document.resources) {
      for (final tag in resource.tags) {
        tags.update(tag, (count) => count + 1, ifAbsent: () => 1);
      }
      for (final key in resource.labels.keys) {
        labels.update(key, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final addresses = <String>{};
    for (final service in services) {
      final primaryIp = service.network?.ip;
      if (primaryIp != null && primaryIp.isNotEmpty) addresses.add(primaryIp);
      for (final endpoint in service.endpoints) {
        final endpointIp = endpoint.ip;
        if (endpointIp != null && endpointIp.isNotEmpty) {
          addresses.add(endpointIp);
        }
      }
    }

    return {
      'hardware': {'totalHardware': hardware.length, 'hardwareByKind': countBy},
      'systems': {
        'totalSystems': systems.length,
        'systemsByType': systemsByType,
        'systemsByOs': systemsByOs,
      },
      'services': {
        'totalServices': services.length,
        'totalIpAddresses': addresses.length,
      },
      'tags': tags,
      'labels': labels,
    };
  }
}
