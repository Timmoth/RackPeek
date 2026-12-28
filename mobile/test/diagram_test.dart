import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rackpeek_mobile/data/inventory_files.dart';
import 'package:rackpeek_mobile/data/inventory_mermaid.dart';
import 'package:rackpeek_mobile/data/inventory_yaml.dart';
import 'package:rackpeek_mobile/data/settings_store.dart';
import 'package:rackpeek_mobile/design.dart';
import 'package:rackpeek_mobile/models/inventory.dart';
import 'package:rackpeek_mobile/screens/diagram_screen.dart';
import 'package:rackpeek_mobile/state/inventory_store.dart';

import 'support/memory_storage.dart';

class _Files implements InventoryFiles {
  final shared = <String, String>{};

  @override
  Future<String?> pick() async => null;

  @override
  Future<void> share(String fileName, String contents, Rect origin) async =>
      shared[fileName] = contents;
}

String _fixture(String name) =>
    File('test/fixtures/diagram/$name').readAsStringSync();

void main() {
  test('diagrams match the ones rpk makes from the same inventory', () {
    final empty = InventoryDocument.empty();
    final document = empty.withChanges(
      planImport(_fixture('config.yaml'), empty).changes,
    );

    expect(physicalMermaid(document), _fixture('topology.mmd'));
    expect(logicalMermaid(document), _fixture('logical.mmd'));
  });

  test('special characters in names and labels are escaped', () {
    final document = InventoryDocument.fromJson({
      'version': 5,
      'resources': [
        {'kind': 'Switch', 'name': r'core "sw" <1>\a'},
        {'kind': 'Server', 'name': 'nas'},
      ],
      'connections': [
        {
          'a': {'resource': 'nas'},
          'b': {'resource': r'core "sw" <1>\a'},
          'label': 'say "hi"',
        },
      ],
    });

    final diagram = physicalMermaid(document);
    expect(
      diagram,
      contains(r'["core #quot;sw#quot; &lt;1&gt;\a<br/>switch"]'),
    );
    expect(diagram, contains('|"say #quot;hi#quot;"|'));
  });

  testWidgets('switches between diagrams and shares the one shown', (
    tester,
  ) async {
    final files = _Files();
    final store =
        InventoryStore(
            null,
            settings: SettingsStore(storage: MemoryKeyValueStorage()),
          )
          ..document = InventoryDocument.fromJson({
            'version': 5,
            'resources': [
              {'kind': 'Server', 'name': 'nas01'},
            ],
            'connections': [],
          });
    await tester.pumpWidget(
      MaterialApp(
        theme: scribeTheme(),
        home: DiagramScreen(
          store: store,
          files: files,
          viewBuilder: (source, label) => Text(label),
        ),
      ),
    );

    expect(find.text('Diagram of hardware and connections'), findsOneWidget);
    await tester.tap(find.byTooltip('Share as Mermaid'));
    expect(files.shared['rackpeek-topology.mmd'], contains('nas01'));

    await tester.tap(find.text('Logical'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Add a system with an IP'), findsOneWidget);
    await tester.tap(find.byTooltip('Share as Mermaid'));
    expect(files.shared, hasLength(1));
  });
}
