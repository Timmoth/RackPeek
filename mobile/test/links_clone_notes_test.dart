import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:rackpeek_mobile/data/settings_store.dart';
import 'package:rackpeek_mobile/design.dart';
import 'package:rackpeek_mobile/models/inventory.dart';
import 'package:rackpeek_mobile/models/inventory_change.dart';
import 'package:rackpeek_mobile/screens/resource_detail_screen.dart';
import 'package:rackpeek_mobile/screens/subnets_screen.dart';
import 'package:rackpeek_mobile/state/inventory_store.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/memory_storage.dart';

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final opened = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

InventoryStore _store(List<Map<String, dynamic>> resources) =>
    InventoryStore(
        null,
        settings: SettingsStore(storage: MemoryKeyValueStorage()),
      )
      ..document = InventoryDocument.fromJson({
        'version': 5,
        'resources': resources,
        'connections': [],
      });

Future<void> _show(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(theme: scribeTheme(), home: screen));
  await tester.pumpAndSettle();
}

void main() {
  late _Launcher launcher;
  setUp(() => UrlLauncherPlatform.instance = launcher = _Launcher());

  testWidgets('an address opens when it is a web page and can be copied', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      },
    );
    final store = _store([
      {
        'kind': 'Service',
        'name': 'media',
        'network': {'ip': '10.0.0.5', 'port': 8096},
        'endpoints': [
          {'ip': '10.0.0.5', 'port': 22},
        ],
      },
    ]);
    await _show(tester, ResourceDetailScreen(store: store, name: 'media'));

    await tester.tap(find.text('10.0.0.5:8096'));
    await tester.tap(find.text('10.0.0.5:22'));
    expect(launcher.opened, ['http://10.0.0.5:8096/']);

    await tester.longPress(find.text('10.0.0.5:22'));
    expect(copied, '10.0.0.5:22');
    await tester.tap(find.byTooltip('Copy 10.0.0.5:8096'));
    expect(copied, '10.0.0.5:8096');
  });

  testWidgets('notes are formatted, and pictures are not fetched', (
    tester,
  ) async {
    final store = _store([
      {
        'kind': 'Server',
        'name': 'nas01',
        'notes':
            '# Upkeep\n\n- [x] clean fans\n\n[manual](https://example.test/m)\n\n'
            '[bad](javascript:alert(1))\n\n![rack](https://example.test/r.png)',
      },
    ]);
    await _show(tester, ResourceDetailScreen(store: store, name: 'nas01'));

    expect(find.text('Upkeep'), findsOneWidget);
    expect(find.byIcon(Icons.check_box), findsOneWidget);
    expect(find.text('[rack]'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    await tester.tapOnText(find.textRange.ofSubstring('manual'));
    await tester.tapOnText(find.textRange.ofSubstring('bad'));
    await tester.pumpAndSettle();
    expect(launcher.opened, ['https://example.test/m']);
    expect(find.textContaining('Could not open'), findsOneWidget);
  });

  testWidgets('cloning copies the details under a new name', (tester) async {
    final store = _store([
      {'kind': 'Server', 'name': 'host'},
      {
        'kind': 'System',
        'name': 'vm',
        'discoveryId': 'machine-1',
        'ip': '10.0.0.5',
        'cores': 4,
        'tags': ['lab'],
        'runsOn': ['host'],
      },
    ]);
    await _show(tester, ResourceDetailScreen(store: store, name: 'vm'));

    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clone'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'HOST');
    await tester.tap(find.widgetWithText(FilledButton, 'Clone'));
    await tester.pumpAndSettle();
    expect(find.textContaining('already exists'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'vm2');
    await tester.tap(find.widgetWithText(FilledButton, 'Clone'));
    await tester.pumpAndSettle();

    expect(find.text('vm2'), findsWidgets);
    final clone = store.document!.byName('vm2')!;
    expect(clone.discoveryId, isNull);
    expect((clone.ip, clone.cores), ('10.0.0.5', 4));
    expect(clone.tags, ['lab']);
    expect(clone.runsOn, ['host']);
    expect(store.document!.byName('vm')!.discoveryId, 'machine-1');
    expect((store.pendingChanges.single as EditChange).isNew, isTrue);
  });

  testWidgets('subnets can be searched and lead to a resource', (tester) async {
    final store = _store([
      {'kind': 'System', 'name': 'dns', 'ip': '10.0.0.2'},
      {'kind': 'System', 'name': 'vm', 'ip': '10.0.0.5'},
    ]);
    await _show(tester, SubnetsScreen(store: store));
    expect(find.text('10.0.0.0/24'), findsOneWidget);
    expect(find.textContaining('10.0.0.3'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'vm');
    await tester.pumpAndSettle();
    expect(find.text('dns'), findsNothing);
    await tester.tap(find.text('vm').last);
    await tester.pumpAndSettle();
    expect(find.text('System'), findsOneWidget);
  });
}
