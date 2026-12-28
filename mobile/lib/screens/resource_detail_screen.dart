import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../design.dart';
import '../models/addresses.dart';
import '../models/inventory.dart';
import '../models/inventory_change.dart';
import '../state/inventory_store.dart';
import 'connect_ports_screen.dart';
import 'edit_resource_screen.dart';
import 'links.dart';

class ResourceDetailScreen extends StatelessWidget {
  const ResourceDetailScreen({
    super.key,
    required this.store,
    required this.name,
  });

  final InventoryStore store;
  final String name;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final document = store.document;
        final resource = document?.byName(name);

        if (document == null || resource == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Resource')),
            body: document == null
                ? const ScribeSpinner()
                : ScribeSheet(
                    children: [
                      InlineNotice(
                        message: '"$name" is not in this inventory.',
                      ),
                    ],
                  ),
          );
        }

        final dependants = document.dependantsOf(resource.name);
        final connections = document.connectionsFor(resource.name);
        final addresses = addressesOf(document, resource);
        final facts = _facts(resource);

        return Scaffold(
          appBar: AppBar(
            backgroundColor: ScribeColors.canvas,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text(resource.name),
            actions: [
              PopupMenuButton<VoidCallback>(
                tooltip: 'More actions',
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => _rename(context, resource),
                    child: const Text('Rename'),
                  ),
                  PopupMenuItem(
                    value: () => _clone(context, resource),
                    child: const Text('Clone'),
                  ),
                  PopupMenuItem(
                    value: () => _delete(context, resource),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: store.refresh,
            child: ScribeSheet(
              children: [
                Row(
                  children: [
                    CategoryMark(icon: resource.glyph),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(resource.name, style: ScribeType.hero),
                          Text(resource.kind, style: ScribeType.metadata),
                        ],
                      ),
                    ),
                  ],
                ),
                if (facts.isNotEmpty || addresses.isEmpty)
                  SurfacePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('Details'),
                        const SizedBox(height: ScribeSpacing.relatedGap),
                        if (facts.isEmpty)
                          const Text(
                            'No details yet.',
                            style: ScribeType.metadata,
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final fact in facts) NoteFact(text: fact),
                            ],
                          ),
                      ],
                    ),
                  ),
                if (addresses.isNotEmpty)
                  SurfacePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('Addresses'),
                        for (final address in addresses) AddressRow(address),
                      ],
                    ),
                  ),
                if (resource.runsOn.isNotEmpty)
                  _linksPanel('Runs on', resource.runsOn, context),
                if (dependants.isNotEmpty)
                  _linksPanel(
                    'Dependants',
                    dependants.map((r) => r.name).toList(),
                    context,
                  ),
                if (connections.isNotEmpty || _hasPorts(resource))
                  SurfacePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('Connections'),
                        const SizedBox(height: ScribeSpacing.relatedGap),
                        for (final connection in connections)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  connection.describe(),
                                  style: ScribeType.body,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remove ${connection.describe()}',
                                icon: const Icon(Icons.close),
                                color: ScribeColors.tertiaryText,
                                onPressed: () =>
                                    _disconnect(context, connection),
                              ),
                            ],
                          ),
                        if (_hasPorts(resource))
                          TextButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ConnectPortsScreen(
                                  store: store,
                                  name: resource.name,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.add_circle),
                            label: const Text('Add connection'),
                          ),
                      ],
                    ),
                  ),
                if (resource.tags.isNotEmpty || resource.labels.isNotEmpty)
                  SurfacePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (resource.tags.isNotEmpty) ...[
                          const SectionLabel('Tags'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final tag in resource.tags)
                                NoteFact(text: tag),
                            ],
                          ),
                        ],
                        if (resource.labels.isNotEmpty) ...[
                          const SizedBox(height: ScribeSpacing.relatedGap),
                          const SectionLabel('Labels'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final entry in resource.labels.entries)
                                NoteFact(text: '${entry.key}: ${entry.value}'),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                if (resource.notes != null && resource.notes!.isNotEmpty)
                  SurfacePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('Notes'),
                        const SizedBox(height: 8),
                        NotesView(resource.notes!),
                      ],
                    ),
                  ),
                ScribeAction(
                  label: 'Edit',
                  secondary: true,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          EditResourceScreen(store: store, resource: resource),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static bool _hasPorts(Resource resource) =>
      resource.ports.any((port) => (port.count ?? 0) > 0);

  Future<void> _rename(BuildContext context, Resource resource) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(
        store: store,
        title: 'Rename',
        initial: resource.name,
        except: resource.name,
      ),
    );
    if (newName == null || newName == resource.name || !context.mounted) return;
    final navigator = Navigator.of(context);
    navigator.pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResourceDetailScreen(store: store, name: newName),
      ),
    );
    await store.renameResource(resource.name, newName);
  }

  Future<void> _clone(BuildContext context, Resource resource) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(
        store: store,
        title: 'Clone',
        initial: '${resource.name}-copy',
      ),
    );
    if (newName == null || !context.mounted) return;
    final navigator = Navigator.of(context);
    final saved = store.cloneResource(resource.name, newName);
    navigator.push(
      MaterialPageRoute(
        builder: (_) => ResourceDetailScreen(store: store, name: newName),
      ),
    );
    await saved;
  }

  Future<void> _delete(BuildContext context, Resource resource) async {
    final document = store.document!;
    final dependants = document.dependantsOf(resource.name).length;
    final connections = document.connectionsFor(resource.name).length;
    final confirmed = await _confirm(
      context,
      title: 'Delete ${resource.name}?',
      message: [
        if (dependants > 0)
          'Anything that runs on it is kept '
              '(${counted(dependants, 'resource')}).',
        if (connections > 0)
          'This also removes ${counted(connections, 'connection')}.',
        store.isLocalMode
            ? 'This cannot be undone.'
            : 'It is also deleted from your server. This cannot be undone.',
      ].join(' '),
      action: 'Delete',
    );
    if (!confirmed || !context.mounted) return;
    Navigator.of(context).pop();
    await store.deleteResource(resource.name);
  }

  Future<void> _disconnect(BuildContext context, Connection connection) async {
    final confirmed = await _confirm(
      context,
      title: 'Remove connection?',
      message: connection.describe(),
      action: 'Remove',
    );
    if (confirmed) await store.applyAll([DisconnectChange(connection)]);
  }

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: ScribeColors.danger,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  static List<String> _facts(Resource resource) {
    final facts = <String>[];

    void add(String? value) {
      if (value != null && value.isNotEmpty) facts.add(value);
    }

    add(resource.model);
    if (resource.ram?.size != null) {
      final mts = resource.ram!.mts;
      add(
        'RAM ${formatDecimal(resource.ram!.size!)} GB'
        '${mts != null ? ' ($mts)' : ''}',
      );
    }
    if (resource.ipmi == true) add('IPMI');
    if (resource.managed != null) {
      add(resource.managed! ? 'Managed' : 'Unmanaged');
    }
    if (resource.poe != null) add(resource.poe! ? 'PoE' : 'No PoE');
    if (resource.speed != null) {
      add('${formatDecimal(resource.speed!)} Gbps');
    }
    if (resource.va != null) add('${resource.va} VA');
    add(resource.description);
    add(resource.type);
    add(resource.os);
    if (resource.cores != null) add('${resource.cores} cores');
    if (resource.ramGb != null) {
      add('RAM ${formatDecimal(resource.ramGb!)} GB');
    }

    for (final cpu in resource.cpus) {
      add('CPU: ${cpu.describe()}');
    }
    for (final drive in resource.drives) {
      add('Drive: ${drive.describe()}');
    }
    for (final gpu in resource.gpus) {
      add('GPU: ${gpu.describe()}');
    }
    for (final port in resource.ports) {
      add('Ports: ${port.describe()}');
    }

    return facts;
  }

  Widget _linksPanel(String title, List<String> names, BuildContext context) {
    return SurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(title),
          const SizedBox(height: 8),
          for (final linkName in names)
            InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ResourceDetailScreen(store: store, name: linkName),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const Icon(
                      CupertinoIcons.link,
                      size: 16,
                      color: ScribeColors.accentText,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      linkName,
                      style: ScribeType.body.copyWith(
                        color: ScribeColors.accentText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.store,
    required this.title,
    required this.initial,
    this.except,
  });

  final InventoryStore store;
  final String title;
  final String initial;
  final String? except;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final error = widget.store.nameError(name, except: widget.except);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _name,
        autofocus: true,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: 'Name',
          errorText: _error,
          errorMaxLines: 3,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.title)),
      ],
    );
  }
}
