import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/api_client.dart';
import '../data/inventory_files.dart';
import '../data/settings_store.dart';
import '../design.dart';
import '../models/inventory.dart';
import '../state/inventory_store.dart';
import 'backup_actions.dart';
import 'connection_screen.dart';
import 'pending_changes_screen.dart';
import 'privacy_policy_screen.dart';
import 'resources_tab.dart';
import 'summary_tab.dart';
import 'tree_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.settings,
    this.baseUrl,
    this.apiKey,
    this.httpClient,
    this.files = const DeviceInventoryFiles(),
  });

  final SettingsStore settings;
  final String? baseUrl;
  final String? apiKey;
  final http.Client? httpClient;
  final InventoryFiles files;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  late final InventoryStore _store;
  int _index = 0;
  ResourceFilter _resourceFilter = const ResourceFilter();
  int _filterRevision = 0;

  void _openResources(ResourceFilter filter) {
    setState(() {
      _resourceFilter = filter;
      _filterRevision++;
      _index = 1;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store = InventoryStore(
      widget.baseUrl != null && widget.apiKey != null
          ? RackPeekApi(
              baseUrl: widget.baseUrl!,
              apiKey: widget.apiKey!,
              client: widget.httpClient,
            )
          : null,
      settings: widget.settings,
    );
    _store.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.baseUrl != null) {
      _store.refresh();
    }
  }

  Future<void> _openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ScribeSpacing.panelPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.baseUrl == null ? 'Offline mode' : 'Server',
                      style: sheetContext.type.sectionLabel,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.baseUrl ?? 'Inventory stored on this device',
                      style: sheetContext.type.body,
                    ),
                    if (widget.baseUrl != null && !_store.isOnline) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Server unavailable. Edits will be saved here and synced when it returns.',
                        style: sheetContext.type.metadata,
                      ),
                    ],
                    if (widget.baseUrl != null && _store.hasPendingChanges) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${counted(_store.pendingChangeCount, 'local change')} waiting to sync',
                        style: sheetContext.type.metadata,
                      ),
                    ],
                    const SizedBox(height: ScribeSpacing.majorSectionGap),
                    Text('Appearance', style: sheetContext.type.sectionLabel),
                    const SizedBox(height: ScribeSpacing.relatedGap),
                    ValueListenableBuilder(
                      valueListenable: widget.settings.appearance,
                      builder: (_, mode, _) => SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          minimumSize: WidgetStatePropertyAll(
                            Size(0, ScribeSpacing.minTarget),
                          ),
                        ),
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('System'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('Light'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('Dark'),
                          ),
                        ],
                        selected: {mode},
                        onSelectionChanged: (choice) =>
                            widget.settings.setAppearance(choice.single),
                      ),
                    ),
                    const SizedBox(height: ScribeSpacing.majorSectionGap),
                    ScribeAction(
                      label: 'Privacy policy',
                      secondary: true,
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const PrivacyPolicyScreen(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: ScribeSpacing.relatedGap),
                    if (_store.loaded) ...[
                      ScribeAction(
                        label: 'Export inventory',
                        secondary: true,
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          exportInventory(context, _store, widget.files);
                        },
                      ),
                      const SizedBox(height: ScribeSpacing.relatedGap),
                      ScribeAction(
                        label: 'Import a RackPeek file',
                        secondary: true,
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          importInventory(context, _store, widget.files);
                        },
                      ),
                      const SizedBox(height: ScribeSpacing.relatedGap),
                    ],
                    if (widget.baseUrl != null) ...[
                      ScribeAction(
                        label: 'Refresh inventory',
                        secondary: true,
                        onPressed: () {
                          _store.refresh();
                          Navigator.of(sheetContext).pop();
                        },
                      ),
                      const SizedBox(height: ScribeSpacing.relatedGap),
                      if (_store.hasPendingChanges) ...[
                        ScribeAction(
                          label: 'Changes waiting to sync',
                          secondary: true,
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            _openPendingChanges();
                          },
                        ),
                        const SizedBox(height: ScribeSpacing.relatedGap),
                      ],
                    ],
                    if (widget.baseUrl == null)
                      ScribeAction(
                        label: 'Connect to a server',
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  ConnectionScreen(settings: widget.settings),
                            ),
                          );
                        },
                      )
                    else
                      ScribeAction(
                        label: 'Use offline mode',
                        danger: true,
                        onPressed: () async {
                          await widget.settings.useLocalMode();
                          if (!sheetContext.mounted) return;
                          Navigator.of(sheetContext).pop();
                          if (!mounted) return;
                          Navigator.of(context).pushAndRemoveUntil(
                            MaterialPageRoute(
                              builder: (_) =>
                                  HomeShell(settings: widget.settings),
                            ),
                            (route) => false,
                          );
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: ScribeSpacing.majorSectionGap),
            ],
          ),
        ),
      ),
    );
  }

  void _openPendingChanges() => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => PendingChangesScreen(store: _store)),
  );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            backgroundColor: context.colors.canvas,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: const Wordmark(),
            actions: [
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(CupertinoIcons.gear),
                onPressed: _openSettings,
              ),
            ],
          ),
          body: Column(
            children: [
              ?_syncBanner(),
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: [
                    SummaryTab(store: _store, onOpenResources: _openResources),
                    ResourcesTab(
                      store: _store,
                      filter: _resourceFilter,
                      filterRevision: _filterRevision,
                    ),
                    TreeTab(store: _store, files: widget.files),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            backgroundColor: context.colors.surface,
            indicatorColor: context.colors.accentSoft,
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(CupertinoIcons.chart_bar),
                label: 'Summary',
              ),
              NavigationDestination(
                icon: Icon(CupertinoIcons.list_bullet),
                label: 'Resources',
              ),
              NavigationDestination(
                icon: Icon(CupertinoIcons.tree),
                label: 'Tree',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget? _syncBanner() {
    if (!_store.loaded) return null;
    final waiting = _store.pendingChangeCount;
    final refused = _store.rejectedChangeCount;
    final String message;
    if (widget.baseUrl == null) {
      if (_store.document!.resources.isEmpty) return null;
      message = 'Offline mode · saved on this device only';
    } else if (_store.isUnauthorized) {
      message = 'The server refused the API key · changes are saved here';
    } else if (!_store.isOnline && _store.connectionError == null) {
      message = 'Updating from the server…';
    } else if (!_store.isOnline) {
      message = [
        'Server unavailable',
        if (_store.lastSyncedAt case final at?) 'copy from ${_when(at)}',
        waiting > 0
            ? '${counted(waiting, 'change')} waiting'
            : 'edits save here',
      ].join(' · ');
    } else if (refused > 0) {
      message = '${counted(refused, 'change')} not accepted by the server';
    } else if (waiting > 0) {
      message = '${counted(waiting, 'change')} syncing to server';
    } else {
      return null;
    }
    final canOpen = widget.baseUrl != null && waiting > 0;
    return Material(
      color: context.colors.surface,
      child: InkWell(
        onTap: canOpen ? _openPendingChanges : null,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: canOpen ? 12 : 8,
          ),
          child: Row(
            children: [
              Expanded(child: Text(message, style: context.type.metadata)),
              if (canOpen) const Icon(Icons.chevron_right, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  String _when(DateTime at) {
    final now = DateTime.now();
    final text = MaterialLocalizations.of(context);
    return DateUtils.isSameDay(at, now)
        ? text.formatTimeOfDay(TimeOfDay.fromDateTime(at))
        : text.formatShortDate(at);
  }
}
