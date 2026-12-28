import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rackpeek_mobile/data/settings_store.dart';
import 'package:rackpeek_mobile/design.dart';
import 'package:rackpeek_mobile/main.dart';

import 'support/memory_storage.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

Brightness _shown(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

void main() {
  for (final (name, colors) in [
    ('light', ScribeColors.light),
    ('dark', ScribeColors.dark),
  ]) {
    test('$name text and icons stay readable', () {
      final text = {
        'text': (colors.primaryText, colors.surface),
        'text on canvas': (colors.primaryText, colors.canvas),
        'metadata': (colors.secondaryText, colors.surface),
        'metadata on canvas': (colors.secondaryText, colors.canvas),
        'label': (colors.tertiaryText, colors.surface),
        'link': (colors.accentText, colors.surface),
        'link on tint': (colors.accentText, colors.accentSoft),
        'text on info': (colors.primaryText, colors.infoSurface),
        'text on warning': (colors.primaryText, colors.warningSurface),
        'error': (colors.danger, colors.surface),
        'button': (Colors.white, colors.accent),
        'delete button': (Colors.white, colors.dangerFill),
      };
      text.forEach((what, pair) {
        expect(
          _contrast(pair.$1, pair.$2),
          greaterThanOrEqualTo(4.5),
          reason: what,
        );
      });
      expect(
        _contrast(colors.accent, colors.accentSoft),
        greaterThanOrEqualTo(3),
      );
    });
  }

  testWidgets('follows the device setting until a choice is made', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    final storage = MemoryKeyValueStorage();
    final settings = SettingsStore(storage: storage);
    await settings.useLocalMode();
    await tester.pumpWidget(RackPeekApp(settings: settings));
    await tester.pumpAndSettle();
    expect(_shown(tester), Brightness.dark);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(_shown(tester), Brightness.light);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(_shown(tester), Brightness.dark);
    expect(
      tester.widget<Text>(find.text('Offline mode')).style!.color,
      ScribeColors.dark.tertiaryText,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      RackPeekApp(settings: SettingsStore(storage: storage)),
    );
    await tester.pumpAndSettle();
    expect(_shown(tester), Brightness.dark);
  });

  test('switching servers keeps the chosen appearance', () async {
    final storage = MemoryKeyValueStorage();
    final settings = SettingsStore(storage: storage);
    await settings.setAppearance(ThemeMode.dark);
    await settings.save('http://rackpeek.test', 'key');
    await settings.clear();

    final reopened = SettingsStore(storage: storage);
    await reopened.loadAppearance();
    expect(reopened.appearance.value, ThemeMode.dark);
  });
}
