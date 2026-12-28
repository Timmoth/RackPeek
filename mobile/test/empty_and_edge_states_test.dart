import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rackpeek_mobile/data/settings_store.dart';
import 'package:rackpeek_mobile/design.dart';
import 'package:rackpeek_mobile/models/inventory.dart';
import 'package:rackpeek_mobile/screens/add_resource_screen.dart';
import 'package:rackpeek_mobile/screens/edit_resource_screen.dart';
import 'package:rackpeek_mobile/screens/home_shell.dart';
import 'package:rackpeek_mobile/screens/resource_detail_screen.dart';
import 'package:rackpeek_mobile/state/inventory_store.dart';

import 'support/memory_storage.dart';

SettingsStore _settings() => SettingsStore(storage: MemoryKeyValueStorage());

InventoryStore _offlineStore(
  List<Map<String, dynamic>> resources, [
  List<Map<String, dynamic>> connections = const [],
]) => InventoryStore(null, settings: _settings())
  ..document = InventoryDocument.fromJson({
    'version': 5,
    'resources': resources,
    'connections': connections,
  });

Widget _app(Widget home) => MaterialApp(theme: scribeTheme(), home: home);

void main() {
  testWidgets('an empty offline inventory explains itself on every tab', (
    tester,
  ) async {
    await tester.pumpWidget(_app(HomeShell(settings: _settings())));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Resources'));
    await tester.pumpAndSettle();
    expect(
      find.text('No resources yet. Tap Add to create your first one.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Tree'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Add one from the Resources tab'),
      findsOneWidget,
    );
  });

  testWidgets('connections show the port at each end', (tester) async {
    final store = _offlineStore(
      [
        {'kind': 'Server', 'name': 'nas01'},
        {'kind': 'Switch', 'name': 'sw01'},
      ],
      [
        {
          'a': {'resource': 'nas01', 'portGroup': 0, 'portIndex': 1},
          'b': {'resource': 'sw01', 'portGroup': 0, 'portIndex': 7},
        },
      ],
    );
    addTearDown(store.dispose);

    await tester.pumpWidget(
      _app(ResourceDetailScreen(store: store, name: 'nas01')),
    );

    expect(find.text('nas01 (port 2) ↔ sw01 (port 8)'), findsOneWidget);
  });

  testWidgets('a link to a missing resource says so', (tester) async {
    final store = _offlineStore([]);
    addTearDown(store.dispose);

    await tester.pumpWidget(
      _app(ResourceDetailScreen(store: store, name: 'gone')),
    );
    await tester.pumpAndSettle();

    expect(find.text('"gone" is not in this inventory.'), findsOneWidget);
  });

  testWidgets('editing notes keeps a fractional speed', (tester) async {
    final store = _offlineStore([
      {'kind': 'AccessPoint', 'name': 'ap01', 'speed': 2.5},
    ]);
    addTearDown(store.dispose);

    await tester.pumpWidget(
      _app(
        EditResourceScreen(
          store: store,
          resource: store.document!.byName('ap01')!,
        ),
      ),
    );
    expect(find.text('2.5'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'Ceiling mounted');
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = store.document!.byName('ap01')!;
    expect(saved.notes, 'Ceiling mounted');
    expect(saved.speed, 2.5);
  });

  testWidgets('switching to a service drops a hardware parent', (tester) async {
    final store = _offlineStore([
      {'kind': 'Server', 'name': 'nas01'},
      {
        'kind': 'System',
        'name': 'vm01',
        'runsOn': ['nas01'],
      },
    ]);
    addTearDown(store.dispose);

    await tester.pumpWidget(_app(AddResourceScreen(store: store)));
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('nas01').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Service'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'web');
    await tester.ensureVisible(find.text('Create'));
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('Pick what this runs on.'), findsOneWidget);
    expect(store.document!.byName('web'), isNull);
  });

  testWidgets('primary action text is white on blue', (tester) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ScribeAction(label: 'Connect', onPressed: () {}),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.text('Connect')).style?.color,
      Colors.white,
    );
  });
}
