import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rackpeek_mobile/data/api_client.dart';
import 'package:rackpeek_mobile/data/settings_store.dart';
import 'package:rackpeek_mobile/models/inventory.dart';
import 'package:rackpeek_mobile/models/inventory_change.dart';
import 'package:rackpeek_mobile/models/port_changes.dart';
import 'package:rackpeek_mobile/state/inventory_store.dart';

import 'support/memory_storage.dart';

Map<String, dynamic> _switch(String name, {int count = 8}) => {
  'kind': 'Switch',
  'name': name,
  'ports': [
    {'type': 'rj45', 'speed': 1, 'count': count},
    {'type': 'sfp+', 'speed': 10, 'count': 2},
  ],
};

PortReference _port(String name, int group, int index) =>
    PortReference(resource: name, portGroup: group, portIndex: index);

/// Records what is sent and refuses anything about a resource called "bad".
class _Server {
  _Server(this.document);

  Map<String, dynamic> document;
  bool reachable = true;
  final posts = <Map<String, dynamic>>[];
  Completer<void>? holdReads;

  late final api = RackPeekApi(
    baseUrl: 'https://server.example.test',
    apiKey: 'key',
    client: MockClient((request) async {
      if (!reachable) throw http.ClientException('down');
      if (request.method == 'GET') {
        final body = jsonEncode(document);
        await holdReads?.future;
        return http.Response(body, 200);
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      posts.add(body);
      final refused = request.body.contains('"bad"');
      if (request.url.path == '/mcp') {
        return http.Response(
          'event: message\ndata: ${jsonEncode({
            'result': {
              'isError': refused,
              'content': [
                {'type': 'text', 'text': "An error occurred invoking 'x': No."},
              ],
            },
          })}\n\n',
          200,
        );
      }
      return refused
          ? http.Response('{"error":"No."}', 400)
          : http.Response('{}', 200);
    }),
  );
}

void main() {
  late SettingsStore settings;
  final stores = <InventoryStore>[];

  setUp(() => settings = SettingsStore(storage: MemoryKeyValueStorage()));
  tearDown(() {
    for (final store in stores) {
      store.dispose();
    }
    stores.clear();
  });

  Future<InventoryStore> open([RackPeekApi? api]) async {
    final store = InventoryStore(api, settings: settings);
    stores.add(store);
    await store.refresh();
    return store;
  }

  group('without a server', () {
    test('deleting detaches children and unplugs connections', () async {
      final store = await open();
      await store.addResource(_switch('sw01'));
      await store.addResource(_switch('sw02'));
      await store.addResource({
        'kind': 'System',
        'name': 'vm01',
        'runsOn': ['sw01'],
      });
      await store.applyAll([
        ConnectChange(
          Connection(a: _port('sw01', 0, 0), b: _port('sw02', 0, 0)),
        ),
      ]);

      await store.deleteResource('SW01');

      expect(store.document!.byName('sw01'), isNull);
      expect(store.document!.byName('vm01')!.runsOn, isEmpty);
      expect(store.document!.connections, isEmpty);
      expect(
        store.pendingChanges.map((change) => change.describe()),
        ['Add sw02', 'Add vm01'],
        reason: 'a resource that never left the device leaves no trace',
      );

      final reopened = await open();
      expect(reopened.document!.resources.map((r) => r.name), ['sw02', 'vm01']);
    });

    test('renaming follows references and survives a restart', () async {
      final store = await open();
      await store.addResource(_switch('sw01'));
      await store.addResource(_switch('sw02'));
      await store.addResource({
        'kind': 'System',
        'name': 'vm01',
        'runsOn': ['sw01'],
      });
      await store.applyAll([
        ConnectChange(
          Connection(a: _port('sw01', 0, 0), b: _port('sw02', 0, 0)),
        ),
      ]);
      await store.renameResource('sw01', 'core');

      final reopened = await open();
      expect(reopened.document!.byName('core'), isNotNull);
      expect(reopened.document!.byName('vm01')!.runsOn, ['core']);
      expect(reopened.document!.connections.single.a.resource, 'core');
    });

    test('fields, tags and labels can be emptied', () async {
      final store = await open();
      await store.addResource({
        'kind': 'Service',
        'name': 'web',
        'network': {'ip': '10.0.0.1', 'port': 80},
        'tags': ['old'],
        'labels': {'a.b': '1', 'keep': '2'},
        'notes': 'gone',
      });
      await store.applyAll([
        EditChange(
          kind: 'Service',
          name: 'web',
          clear: [
            ['network', 'port'],
            ['tags'],
            ['labels', 'a.b'],
            ['notes'],
          ],
        ),
      ]);

      final web = store.document!.byName('web')!;
      expect(web.network!.ip, '10.0.0.1');
      expect(web.network!.port, isNull);
      expect(web.tags, isEmpty);
      expect(web.labels, {'keep': '2'});
      expect(web.notes, isNull);
      expect(store.pendingChangeCount, 1);
    });

    test('a port takes one connection', () async {
      final store = await open();
      for (final name in ['a', 'b', 'c']) {
        await store.addResource(_switch(name));
      }
      await store.applyAll([
        ConnectChange(Connection(a: _port('a', 0, 0), b: _port('b', 0, 0))),
        ConnectChange(Connection(a: _port('c', 0, 0), b: _port('a', 0, 0))),
      ]);
      expect(store.document!.connections.single.a.resource, 'c');
    });
  });

  group('with a server', () {
    test('the saved copy shows before the server answers', () async {
      final server = _Server({
        'version': 5,
        'resources': [_switch('sw01')],
        'connections': [],
      });
      await open(server.api);

      server.holdReads = Completer();
      final store = InventoryStore(server.api, settings: settings);
      stores.add(store);
      final shown = Completer<void>();
      store.addListener(() {
        if (!shown.isCompleted) shown.complete();
      });
      final refresh = store.refresh();
      await shown.future;

      expect(store.document!.byName('sw01'), isNotNull);
      expect(store.isOnline, isFalse);
      expect(store.lastSyncedAt, isNotNull);

      server.holdReads!.complete();
      await refresh;
      expect(store.isOnline, isTrue);
    });

    test('one refused change does not hold up the others', () async {
      final server = _Server({
        'version': 5,
        'resources': [_switch('sw01')],
        'connections': [],
      });
      final store = await open(server.api);
      server.reachable = false;
      await store.addResource({'kind': 'Server', 'name': 'bad'});
      await store.renameResource('sw01', 'core');
      await store.applyPatch({'kind': 'Server', 'name': 'bad', 'ipmi': true});
      await store.addResource({'kind': 'Server', 'name': 'good'});
      expect(store.isOnline, isFalse);
      expect(store.pendingChangeCount, 4);

      server.reachable = true;
      await store.refresh();

      expect(store.isOnline, isTrue);
      expect(
        store.pendingChanges.map((change) => (change.describe(), change.error)),
        [('Add bad', 'No.'), ('Edit bad', null)],
      );
      expect(store.document!.byName('bad'), isNotNull);

      for (final change in store.pendingChanges) {
        await store.discardChange(change);
      }
      expect(store.document!.byName('bad'), isNull);
      expect((await open(server.api)).hasPendingChanges, isFalse);
    });

    test('an edit made while refreshing is not overwritten', () async {
      final server = _Server({
        'version': 5,
        'resources': [
          {'kind': 'Server', 'name': 'nas01'},
        ],
        'connections': [],
      });
      final store = await open(server.api);
      server.holdReads = Completer();
      final refresh = store.refresh();
      await Future<void>.delayed(Duration.zero);
      await store.applyPatch({
        'kind': 'Server',
        'name': 'nas01',
        'notes': 'new',
      });
      server.document = {
        'version': 5,
        'resources': [
          {'kind': 'Server', 'name': 'nas01', 'notes': 'new'},
        ],
        'connections': [],
      };
      server.holdReads!.complete();
      await refresh;
      expect(store.document!.byName('nas01')!.notes, 'new');
    });

    test('emptying a field replaces only that resource', () async {
      final server = _Server({
        'version': 5,
        'resources': [
          {
            'kind': 'Server',
            'name': 'nas01',
            'notes': 'old',
            'tags': ['x'],
          },
          _switch('sw01'),
        ],
        'connections': [],
      });
      final store = await open(server.api);
      await store.applyAll([
        EditChange(
          kind: 'Server',
          name: 'nas01',
          clear: [
            ['notes'],
          ],
        ),
      ]);

      final post = server.posts.single;
      expect(post['mode'], 'Replace');
      expect(
        post['json'],
        isNull,
        reason: 'a JSON replacement makes the server drop its connections',
      );
      expect(post['yaml'], '''
version: 5
resources:
- kind: Server
  name: nas01
  tags:
  - x
''');
    });

    test('an offline delete of a server resource is sent later', () async {
      final server = _Server({
        'version': 5,
        'resources': [_switch('sw01')],
        'connections': [],
      });
      final store = await open(server.api);
      server.reachable = false;
      await store.deleteResource('sw01');
      expect(store.document!.resources, isEmpty);
      expect(store.pendingChanges.single, isA<DeleteChange>());

      server
        ..reachable = true
        ..document = {'version': 5, 'resources': [], 'connections': []};
      await store.refresh();
      expect(server.posts.single['params'], {
        'name': 'delete_resource',
        'arguments': {'name': 'sw01'},
      });
      expect(store.hasPendingChanges, isFalse);
    });
  });

  test('removing a port group moves the connections after it', () {
    final document = InventoryDocument.fromJson({
      'version': 5,
      'resources': [_switch('sw01'), _switch('sw02')],
      'connections': [
        Connection(a: _port('sw01', 0, 0), b: _port('sw02', 0, 0)).toJson(),
        Connection(
          a: _port('sw02', 0, 1),
          b: _port('sw01', 1, 1),
          label: 'uplink',
        ).toJson(),
      ],
    });

    final moved = movedConnections(document, 'sw01', [1], [2]);
    final after = document.withChanges([...moved.before, ...moved.after]);

    final kept = after.connections.single;
    expect(kept.label, 'uplink');
    expect(kept.b.portGroup, 0);
    expect(kept.b.portIndex, 1);
  });
}
