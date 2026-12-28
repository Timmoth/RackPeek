import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rackpeek_mobile/data/inventory_files.dart';
import 'package:rackpeek_mobile/data/settings_store.dart';
import 'package:rackpeek_mobile/design.dart';
import 'package:rackpeek_mobile/models/inventory.dart';
import 'package:rackpeek_mobile/screens/connect_ports_screen.dart';
import 'package:rackpeek_mobile/screens/edit_resource_screen.dart';
import 'package:rackpeek_mobile/screens/home_shell.dart';
import 'package:rackpeek_mobile/screens/resource_detail_screen.dart';
import 'package:rackpeek_mobile/state/inventory_store.dart';

import 'support/memory_storage.dart';

SettingsStore _settings() => SettingsStore(storage: MemoryKeyValueStorage());

InventoryStore _store(List<Map<String, dynamic>> resources) =>
    InventoryStore(null, settings: _settings())
      ..document = InventoryDocument.fromJson({
        'version': 5,
        'resources': resources,
        'connections': [],
      });

Future<void> _open(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: scribeTheme(),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => screen)),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class _Files implements InventoryFiles {
  String? shared;

  @override
  Future<String?> pick() async =>
      'version: 5\nresources:\n- kind: Server\n  name: imported\n';

  @override
  Future<void> share(String fileName, String contents, Rect origin) async =>
      shared = contents;
}

void main() {
  testWidgets('a resource can be renamed and deleted', (tester) async {
    final store = _store([
      {'kind': 'Server', 'name': 'nas01'},
      {'kind': 'Server', 'name': 'nas02'},
    ]);
    addTearDown(store.dispose);
    await _open(tester, ResourceDetailScreen(store: store, name: 'nas01'));

    await _tap(tester, find.byTooltip('More actions'));
    await _tap(tester, find.text('Rename'));
    await tester.enterText(find.byType(TextField), 'NAS02');
    await _tap(tester, find.widgetWithText(FilledButton, 'Rename'));
    expect(find.textContaining('already exists'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'vault');
    await _tap(tester, find.widgetWithText(FilledButton, 'Rename'));
    expect(find.text('vault'), findsWidgets);
    expect(store.document!.byName('nas01'), isNull);

    await _tap(tester, find.byTooltip('More actions'));
    await _tap(tester, find.text('Delete'));
    await _tap(tester, find.text('Cancel'));
    expect(store.document!.byName('vault'), isNotNull);
    await _tap(tester, find.byTooltip('More actions'));
    await _tap(tester, find.text('Delete'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(store.document!.resources.single.name, 'nas02');
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('drives are added and an emptied field is cleared', (
    tester,
  ) async {
    final store = _store([
      {'kind': 'Desktop', 'name': 'pc', 'model': 'Old'},
    ]);
    addTearDown(store.dispose);
    await _open(
      tester,
      EditResourceScreen(store: store, resource: store.document!.byName('pc')!),
    );

    await tester.enterText(find.byType(TextField).first, '');
    await _tap(tester, find.text('Add drive'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
    expect(find.text('Type is required.'), findsOneWidget);
    await _tap(tester, find.byType(DropdownButtonFormField<String>));
    await _tap(tester, find.text('nvme').last);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Size (GB)'),
      '2000',
    );
    await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
    expect(find.text('2000 GB nvme'), findsOneWidget);
    await _tap(tester, find.text('Save'));

    final pc = store.document!.byName('pc')!;
    expect(pc.model, isNull);
    expect(pc.drives.single.size, 2000);
  });

  testWidgets('a number that cannot be read is not silently dropped', (
    tester,
  ) async {
    final store = _store([
      {'kind': 'Ups', 'name': 'ups01', 'va': 900},
    ]);
    addTearDown(store.dispose);
    await _open(
      tester,
      EditResourceScreen(
        store: store,
        resource: store.document!.byName('ups01')!,
      ),
    );
    await tester.enterText(find.byType(TextField).at(1), '9x');
    await _tap(tester, find.text('Save'));
    expect(find.text('VA must be a whole number.'), findsOneWidget);
    expect(store.document!.byName('ups01')!.va, 900);
  });

  testWidgets('a service endpoint follows an edit to its address', (
    tester,
  ) async {
    final store = _store([
      {
        'kind': 'Service',
        'name': 'web',
        'network': {'ip': '10.0.0.1', 'port': 80},
        'endpoints': [
          {'ip': '10.0.0.1', 'port': 80},
          {'ip': '10.0.0.9', 'port': 81},
        ],
      },
    ]);
    addTearDown(store.dispose);
    await _open(
      tester,
      EditResourceScreen(
        store: store,
        resource: store.document!.byName('web')!,
      ),
    );
    await tester.enterText(find.byType(TextField).first, '10.0.0.2');
    await _tap(tester, find.text('Save'));
    expect(store.document!.byName('web')!.endpoints.map((e) => e.describe()), [
      '10.0.0.2:80',
      '10.0.0.9:81',
    ]);
  });

  testWidgets('two ports are connected', (tester) async {
    Map<String, dynamic> device(String name) => {
      'kind': 'Switch',
      'name': name,
      'ports': [
        {'type': 'rj45', 'count': 2},
      ],
    };
    final store = _store([device('sw01'), device('sw02')]);
    addTearDown(store.dispose);
    await _open(tester, ConnectPortsScreen(store: store, name: 'sw01'));

    await _tap(tester, find.byType(DropdownButtonFormField<(int, int)>));
    await _tap(tester, find.text('Port 2 · rj45').last);
    await _tap(tester, find.byType(DropdownButtonFormField<String>));
    await _tap(tester, find.text('sw02').last);
    await _tap(tester, find.byType(DropdownButtonFormField<(int, int)>).last);
    await _tap(tester, find.text('Port 1 · rj45').last);
    await _tap(tester, find.text('Connect'));
    expect(
      store.document!.connections.single.describe(),
      'sw01 (port 2) ↔ sw02 (port 1)',
    );
  });

  testWidgets('settings import a file and export the inventory', (
    tester,
  ) async {
    final files = _Files();
    await tester.pumpWidget(
      MaterialApp(
        theme: scribeTheme(),
        home: HomeShell(settings: _settings(), files: files),
      ),
    );
    await tester.pumpAndSettle();

    await _tap(tester, find.byTooltip('Settings'));
    await _tap(tester, find.text('Import a RackPeek file'));
    expect(find.text('1 new, 0 updated, 0 connections.'), findsOneWidget);
    await _tap(tester, find.text('Import'));
    await _tap(tester, find.text('Resources'));
    expect(find.text('imported'), findsOneWidget);

    await _tap(tester, find.byTooltip('Settings'));
    await _tap(tester, find.text('Export inventory'));
    expect(files.shared, contains('name: imported'));
  });
}
