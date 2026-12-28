import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/settings_store.dart';
import 'design.dart';
import 'screens/connection_screen.dart';
import 'screens/home_shell.dart';

void main() {
  runApp(const RackPeekApp());
}

class RackPeekApp extends StatefulWidget {
  const RackPeekApp({super.key, this.settings});

  final SettingsStore? settings;

  @override
  State<RackPeekApp> createState() => _RackPeekAppState();
}

class _RackPeekAppState extends State<RackPeekApp> {
  late final SettingsStore _settings = widget.settings ?? SettingsStore();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _settings.appearance,
      builder: (context, mode, _) => MaterialApp(
        title: 'RackPeek',
        debugShowCheckedModeBanner: false,
        theme: scribeTheme(),
        darkTheme: scribeTheme(Brightness.dark),
        themeMode: mode,
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: Theme.of(context).brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: child!,
        ),
        home: _StartupGate(settings: _settings),
      ),
    );
  }
}

class _StartupGate extends StatefulWidget {
  const _StartupGate({required this.settings});

  final SettingsStore settings;

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  SettingsStore get _settings => widget.settings;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _startup();
  }

  Future<void> _startup() async {
    await _settings.loadAppearance();
    final saved = await _settings.load();
    final localMode = await _settings.isLocalMode();
    if (!mounted) return;
    setState(() => _checking = false);
    if (saved != null) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => HomeShell(
            settings: _settings,
            baseUrl: saved.baseUrl,
            apiKey: saved.apiKey,
          ),
        ),
      );
    } else if (localMode) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => HomeShell(settings: _settings)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        body: Center(child: CupertinoActivityIndicator(radius: 16)),
      );
    }
    return ConnectionScreen(settings: _settings);
  }
}
