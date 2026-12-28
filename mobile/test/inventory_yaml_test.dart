import 'package:flutter_test/flutter_test.dart';
import 'package:rackpeek_mobile/data/inventory_yaml.dart';
import 'package:rackpeek_mobile/models/inventory.dart';

final _document = InventoryDocument.fromJson({
  'version': 5,
  'resources': [
    {
      'kind': 'Server',
      'name': '123',
      'ram': {'size': 64.5},
      'cpus': [
        {'model': 'Intel: "N100"', 'cores': 4},
      ],
      'ports': [
        {'type': 'rj45', 'speed': 2.5, 'count': 2},
      ],
      'tags': ['yes', '007', '# not a comment'],
      'labels': {'rack': '1.0', 'empty: key': 'true'},
      'notes': 'First line\n\n  - indented\ttab\\\n🖥 "quoted" \n\n',
      'runsOn': [],
    },
    {
      'kind': 'AccessPoint',
      'name': 'null',
      'ports': [
        {'type': 'rj45', 'count': 1},
      ],
    },
  ],
  'connections': [
    {
      'a': {'resource': '123', 'portGroup': 0, 'portIndex': 1},
      'b': {'resource': 'null', 'portGroup': 0, 'portIndex': 0},
      'label': 'up',
    },
  ],
});

void main() {
  test('an exported inventory imports unchanged', () {
    final yaml = inventoryToYaml(_document);
    final empty = InventoryDocument.empty();
    final plan = planImport(yaml, empty);

    expect((plan.added, plan.updated, plan.connections), (2, 0, 1));
    expect(plan.skipped, isEmpty);
    final restored = empty.withChanges(plan.changes);
    expect(inventoryToYaml(restored), yaml);
    expect(restored.byName('123')!.notes, _document.byName('123')!.notes);
    expect(restored.byName('123')!.labels, _document.byName('123')!.labels);
    expect(restored.byName('123')!.tags, _document.byName('123')!.tags);
  });

  test('importing the same file twice changes nothing', () {
    final plan = planImport(inventoryToYaml(_document), _document);
    expect(plan.changes, isEmpty);
  });

  test('importing reports what it cannot use and keeps the rest', () {
    final plan = planImport('''
version: 5
resources:
- kind: Accesspoint
  name: ap01
- kind: Toaster
  name: bread
- kind: Server
  name: "null"
- kind: System
  name: vm01
  cores: lots
- kind: System
  name: vm02
  runsOn: ap01
connections:
- a: {resource: ap01, portGroup: 0, portIndex: 0}
  b: {resource: vm02, portGroup: 0, portIndex: 0}
''', _document);

    final result = _document.withChanges(plan.changes);
    expect(result.byName('ap01')!.kind, 'AccessPoint');
    expect(result.byName('vm02')!.runsOn, ['ap01']);
    expect(result.byName('null')!.kind, 'AccessPoint');
    expect(result.byName('vm01'), isNull);
    expect(plan.added, 2);
    expect(plan.skipped, hasLength(4));
  });

  for (final (text, message) in [
    ('hello', 'not a RackPeek'),
    ('a: [', 'not valid YAML'),
    ('version: 9\nresources: []', 'newer version'),
    ('version: 1\nresources: []', 'older version'),
  ]) {
    test('importing "${text.split('\n').first}" explains the problem', () {
      expect(
        () => planImport(text, InventoryDocument.empty()),
        throwsA(
          isA<ImportException>().having(
            (error) => error.message,
            'message',
            contains(message),
          ),
        ),
      );
    });
  }
}
