import 'package:flutter/material.dart';

import '../design.dart';
import '../models/inventory.dart';
import '../models/inventory_change.dart';
import '../state/inventory_store.dart';

class ConnectPortsScreen extends StatefulWidget {
  const ConnectPortsScreen({
    super.key,
    required this.store,
    required this.name,
  });

  final InventoryStore store;
  final String name;

  @override
  State<ConnectPortsScreen> createState() => _ConnectPortsScreenState();
}

class _ConnectPortsScreenState extends State<ConnectPortsScreen> {
  final _label = TextEditingController();
  PortReference? _from;
  String? _other;
  PortReference? _to;
  String? _error;

  InventoryDocument get _document => widget.store.document!;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  List<PortReference> _portsOf(String name) {
    final groups = _document.byName(name)?.ports ?? const [];
    return [
      for (var group = 0; group < groups.length; group++)
        for (var index = 0; index < (groups[group].count ?? 0); index++)
          PortReference(resource: name, portGroup: group, portIndex: index),
    ];
  }

  Future<void> _connect() async {
    final from = _from;
    final to = _to;
    if (from == null || to == null) {
      setState(() => _error = 'Choose a port at each end.');
      return;
    }
    if (from.matches(to)) {
      setState(() => _error = 'A port cannot be connected to itself.');
      return;
    }
    final label = _label.text.trim();
    await widget.store.applyAll([
      ConnectChange(
        Connection(a: from, b: to, label: label.isEmpty ? null : label),
      ),
    ]);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final others =
        _document.resources
            .where((resource) => _portsOf(resource.name).isNotEmpty)
            .map((resource) => resource.name)
            .toList()
          ..sort();
    final replaced = {
      for (final port in [?_from, ?_to]) ?_document.connectionAt(port),
    };

    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.colors.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Add connection'),
      ),
      body: ScribeSheet(
        children: [
          SurfacePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionLabel('From ${widget.name}'),
                const SizedBox(height: ScribeSpacing.relatedGap),
                _portPicker(
                  widget.name,
                  _from,
                  (port) => setState(() => _from = port),
                ),
              ],
            ),
          ),
          SurfacePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionLabel('To'),
                const SizedBox(height: ScribeSpacing.relatedGap),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Resource'),
                  items: [
                    for (final name in others)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: (name) => setState(() {
                    _other = name;
                    _to = null;
                  }),
                ),
                if (_other case final other?) ...[
                  const SizedBox(height: ScribeSpacing.relatedGap),
                  _portPicker(other, _to, (port) => setState(() => _to = port)),
                ],
              ],
            ),
          ),
          SurfacePanel(
            child: TextField(
              controller: _label,
              decoration: const InputDecoration(
                labelText: 'Label (optional)',
                hintText: 'uplink',
              ),
            ),
          ),
          for (final connection in replaced)
            InlineNotice(message: 'This replaces ${connection.describe()}.'),
          if (_error != null) InlineNotice(message: _error!, isError: true),
          ScribeAction(
            label: 'Connect',
            busy: widget.store.busy,
            onPressed: _connect,
          ),
        ],
      ),
    );
  }

  Widget _portPicker(
    String name,
    PortReference? selected,
    ValueChanged<PortReference?> onChanged,
  ) {
    final groups = _document.byName(name)!.ports;
    return DropdownButtonFormField<(int, int)>(
      key: ValueKey('port $name'),
      isExpanded: true,
      initialValue: selected == null
          ? null
          : (selected.portGroup, selected.portIndex),
      decoration: const InputDecoration(labelText: 'Port'),
      items: [
        for (final port in _portsOf(name))
          DropdownMenuItem(
            value: (port.portGroup, port.portIndex),
            child: Text(
              [
                if (groups.length > 1) 'Group ${port.portGroup + 1}',
                'Port ${port.portIndex + 1}',
                ?groups[port.portGroup].type,
                if (_document.connectionAt(port) != null) 'in use',
              ].join(' · '),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (port) => onChanged(
        port == null
            ? null
            : PortReference(
                resource: name,
                portGroup: port.$1,
                portIndex: port.$2,
              ),
      ),
    );
  }
}
