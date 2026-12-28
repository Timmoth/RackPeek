import 'dart:convert';

import 'package:flutter/material.dart';

import '../design.dart';
import '../models/inventory.dart';
import '../models/inventory_change.dart';
import '../models/port_changes.dart';
import '../state/inventory_store.dart';
import 'parts_editor.dart';

class EditResourceScreen extends StatefulWidget {
  const EditResourceScreen({
    super.key,
    required this.store,
    required this.resource,
  });

  final InventoryStore store;
  final Resource resource;

  @override
  State<EditResourceScreen> createState() => _EditResourceScreenState();
}

class _EditResourceScreenState extends State<EditResourceScreen> {
  late final TextEditingController _model;
  late final TextEditingController _description;
  late final TextEditingController _ramSize;
  late final TextEditingController _ramMts;
  late final TextEditingController _os;
  late final TextEditingController _cores;
  late final TextEditingController _systemRam;
  late final TextEditingController _ip;
  late final TextEditingController _port;
  late final TextEditingController _protocol;
  late final TextEditingController _url;
  late final TextEditingController _speed;
  late final TextEditingController _va;
  late final TextEditingController _notes;
  late final TextEditingController _newTag;

  late bool? _ipmi;
  late bool? _managed;
  late bool? _poe;
  late String? _type;
  late List<String> _tags;
  late Map<String, String> _labels;
  late List<String> _runsOn;
  late final Map<TextEditingController, String> _initialText;

  late final Map<String, List<Map<String, dynamic>>> _initialParts;
  late final Map<String, List<Map<String, dynamic>>> _parts;
  late List<int?> _portOrigins;

  String? _error;

  static const _systemTypes = [
    'baremetal',
    'hypervisor',
    'vm',
    'container',
    'embedded',
    'cloud',
    'cluster',
    'other',
  ];

  @override
  void initState() {
    super.initState();
    final r = widget.resource;
    _model = TextEditingController(text: r.model ?? '');
    _description = TextEditingController(text: r.description ?? '');
    _ramSize = TextEditingController(
      text: r.ram?.size != null ? formatDecimal(r.ram!.size!) : '',
    );
    _ramMts = TextEditingController(text: r.ram?.mts?.toString() ?? '');
    _os = TextEditingController(text: r.os ?? '');
    _cores = TextEditingController(text: r.cores?.toString() ?? '');
    _systemRam = TextEditingController(
      text: r.ramGb != null ? formatDecimal(r.ramGb!) : '',
    );
    _ip = TextEditingController(text: r.ip ?? r.network?.ip ?? '');
    _port = TextEditingController(text: r.network?.port?.toString() ?? '');
    _protocol = TextEditingController(text: r.network?.protocol ?? '');
    _url = TextEditingController(text: r.network?.url ?? '');
    _speed = TextEditingController(
      text: r.speed != null ? formatDecimal(r.speed!) : '',
    );
    _va = TextEditingController(text: r.va?.toString() ?? '');
    _notes = TextEditingController(text: r.notes ?? '');
    _newTag = TextEditingController();

    _ipmi = r.ipmi;
    _managed = r.managed;
    _poe = r.poe;
    _type = r.type;
    _tags = List.of(r.tags);
    _labels = Map.of(r.labels);
    _runsOn = List.of(r.runsOn);

    final raw = findResource(
      widget.store.document?.toJson() ?? const {},
      r.name,
    );
    _initialParts = {
      for (final key in const ['cpus', 'drives', 'gpus', 'ports'])
        key: (raw?[key] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>(),
    };
    _parts = Map.of(_initialParts);
    _portOrigins = [for (var i = 0; i < _initialParts['ports']!.length; i++) i];

    _initialText = {
      for (final controller in _trackedControllers) controller: controller.text,
    };
    for (final controller in _trackedControllers) {
      controller.addListener(_onTrackedFieldChanged);
    }
  }

  List<TextEditingController> get _trackedControllers => [
    _model,
    _description,
    _ramSize,
    _ramMts,
    _os,
    _cores,
    _systemRam,
    _ip,
    _port,
    _protocol,
    _url,
    _speed,
    _va,
    _notes,
  ];

  void _onTrackedFieldChanged() {
    if (mounted) setState(() {});
  }

  bool get _hasUnsavedChanges {
    final r = widget.resource;
    return _trackedControllers.any(
          (controller) => controller.text != _initialText[controller],
        ) ||
        _ipmi != r.ipmi ||
        _managed != r.managed ||
        _poe != r.poe ||
        _type != r.type ||
        !_listEquals(_tags, r.tags) ||
        !_mapsEqual(_labels, r.labels) ||
        !_listEquals(_runsOn, r.runsOn) ||
        _parts.keys.any(_partsChanged);
  }

  bool _partsChanged(String key) =>
      jsonEncode(_parts[key]) != jsonEncode(_initialParts[key]);

  @override
  void dispose() {
    for (final controller in _trackedControllers) {
      controller.removeListener(_onTrackedFieldChanged);
    }
    for (final controller in [
      _model,
      _description,
      _ramSize,
      _ramMts,
      _os,
      _cores,
      _systemRam,
      _ip,
      _port,
      _protocol,
      _url,
      _speed,
      _va,
      _notes,
      _newTag,
      _newLabelKey,
      _newLabelValue,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// The edit that turns the saved resource into what the form shows.
  EditChange _edit() {
    final r = widget.resource;
    final set = <String, dynamic>{};
    final clear = <List<String>>[];

    void put(List<String> path, Object? value) {
      if (value == null || (value is List && value.isEmpty)) {
        clear.add(path);
        return;
      }
      var target = set;
      for (final key in path.take(path.length - 1)) {
        target =
            target.putIfAbsent(key, () => <String, dynamic>{})
                as Map<String, dynamic>;
      }
      target[path.last] = value;
    }

    void text(List<String> path, TextEditingController controller) {
      if (controller.text == _initialText[controller]) return;
      final value = controller.text.trim();
      put(path, value.isEmpty ? null : value);
    }

    void number(
      List<String> path,
      TextEditingController controller,
      String label, {
      bool decimal = false,
    }) {
      if (controller.text == _initialText[controller]) return;
      final value = controller.text.trim();
      if (value.isEmpty) return put(path, null);
      final parsed = decimal ? double.tryParse(value) : int.tryParse(value);
      if (parsed == null || parsed < 0) {
        throw FormatException(
          decimal
              ? '$label must be a number.'
              : '$label must be a whole number.',
        );
      }
      put(path, parsed);
    }

    switch (r.kind) {
      case 'Server':
        number(const ['ram', 'size'], _ramSize, 'RAM', decimal: true);
        number(const ['ram', 'mts'], _ramMts, 'RAM speed');
        if (_ipmi != r.ipmi) put(const ['ipmi'], _ipmi);
      case 'Desktop' || 'Laptop':
        text(const ['model'], _model);
        number(const ['ram', 'size'], _ramSize, 'RAM', decimal: true);
        number(const ['ram', 'mts'], _ramMts, 'RAM speed');
      case 'Switch' || 'Router' || 'Firewall':
        text(const ['model'], _model);
        if (_managed != r.managed) put(const ['managed'], _managed);
        if (_poe != r.poe) put(const ['poe'], _poe);
      case 'AccessPoint':
        text(const ['model'], _model);
        number(const ['speed'], _speed, 'Speed', decimal: true);
      case 'Ups':
        text(const ['model'], _model);
        number(const ['va'], _va, 'VA');
      case 'Other':
        text(const ['model'], _model);
        text(const ['description'], _description);
      case 'System':
        if (_type != r.type) put(const ['type'], _type);
        text(const ['os'], _os);
        number(const ['cores'], _cores, 'Cores');
        number(const ['ram'], _systemRam, 'RAM', decimal: true);
        text(const ['ip'], _ip);
      case 'Service':
        text(const ['network', 'ip'], _ip);
        number(const ['network', 'port'], _port, 'Port');
        text(const ['network', 'protocol'], _protocol);
        text(const ['network', 'url'], _url);
        _updateEndpoints(set, clear);
    }
    if (!_listEquals(_runsOn, r.runsOn)) put(const ['runsOn'], _runsOn);
    for (final key in _parts.keys.where(_partsChanged)) {
      put([key], _parts[key]);
    }
    if (!_listEquals(_tags, r.tags)) put(const ['tags'], _tags);
    for (final key in r.labels.keys) {
      if (!_labels.containsKey(key)) clear.add(['labels', key]);
    }
    for (final entry in _labels.entries) {
      if (r.labels[entry.key] != entry.value) {
        put(['labels', entry.key], entry.value);
      }
    }
    if (_notes.text != _initialText[_notes]) {
      put(const ['notes'], _notes.text.trim().isEmpty ? null : _notes.text);
    }
    return EditChange(kind: r.kind, name: r.name, set: set, clear: clear);
  }

  /// A service's main address is usually repeated in its published endpoints,
  /// so the matching endpoint follows an edit to the address.
  void _updateEndpoints(Map<String, dynamic> set, List<List<String>> clear) {
    final raw = findResource(
      widget.store.document?.toJson() ?? const {},
      widget.resource.name,
    );
    final network = raw?['network'];
    final endpoints = raw?['endpoints'];
    if (network is! Map<String, dynamic> || endpoints is! List) return;
    if (set.isEmpty && clear.isEmpty) return;

    final edited = {'network': copyJson(network)};
    mergeJson(edited, copyJson(set));
    EditChange(kind: '', name: '', clear: clear).clearIn(edited);
    var found = false;
    final next = [
      for (final endpoint in endpoints.cast<Map<String, dynamic>>())
        if (endpoint['ip'] == network['ip'] &&
            endpoint['port'] == network['port'] &&
            (found = true))
          edited['network']
        else
          endpoint,
    ];
    if (found) set['endpoints'] = next;
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (!_hasUnsavedChanges) {
      Navigator.of(context).pop();
      return;
    }

    try {
      final edit = _edit();
      final moved = _partsChanged('ports')
          ? movedConnections(
              widget.store.document!,
              widget.resource.name,
              _portOrigins,
              [for (final port in _parts['ports']!) port['count'] as int? ?? 0],
            )
          : (before: <InventoryChange>[], after: <InventoryChange>[]);
      await widget.store.applyAll([...moved.before, edit, ...moved.after]);
      if (!mounted) return;
      Navigator.of(context).pop();
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  static bool _mapsEqual(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.resource;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: ScribeColors.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Edit ${r.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (_hasUnsavedChanges) ...[
              const SizedBox(height: 2),
              Text(
                'Not saved',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: ScribeColors.danger),
              ),
            ],
          ],
        ),
      ),
      body: ScribeSheet(
        children: [
          if (_hasScalars) ...[
            SurfacePanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionLabel('Details'),
                  const SizedBox(height: ScribeSpacing.relatedGap),
                  ..._scalarInputs(),
                ],
              ),
            ),
          ],
          if (widget.resource.hasProcessors) ...[
            _partsPanel('cpus', 'CPUs', 'CPU', _cpuFields, _describeCpu),
            _partsPanel('gpus', 'GPUs', 'GPU', _gpuFields, _describeGpu),
          ],
          if (widget.resource.hasDrives)
            _partsPanel(
              'drives',
              'Drives',
              'drive',
              _driveFields,
              _describeDrive,
            ),
          if (widget.resource.isHardware) _portsPanel(),
          _tagsPanel(),
          _labelsPanel(),
          SurfacePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionLabel('Notes'),
                const SizedBox(height: ScribeSpacing.relatedGap),
                TextField(
                  controller: _notes,
                  minLines: 3,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    hintText: 'Markdown, as in the web UI',
                  ),
                ),
              ],
            ),
          ),
          if (_error != null) InlineNotice(message: _error!, isError: true),
          ScribeAction(
            label: 'Save',
            busy: widget.store.busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }

  bool get _hasScalars => const {
    'Server',
    'Desktop',
    'Laptop',
    'Switch',
    'Router',
    'Firewall',
    'AccessPoint',
    'Ups',
    'Other',
    'System',
    'Service',
  }.contains(widget.resource.kind);

  List<Widget> _scalarInputs() {
    switch (widget.resource.kind) {
      case 'Server':
        return [
          _field(_ramSize, 'RAM (GB)', TextInputType.number),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_ramMts, 'RAM speed (MT/s)', TextInputType.number),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _triSwitch('IPMI', _ipmi, (v) => setState(() => _ipmi = v)),
        ];
      case 'Desktop' || 'Laptop':
        return [
          _field(_model, 'Model'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_ramSize, 'RAM (GB)', TextInputType.number),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_ramMts, 'RAM speed (MT/s)', TextInputType.number),
        ];
      case 'Switch' || 'Router' || 'Firewall':
        return [
          _field(_model, 'Model'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _triSwitch('Managed', _managed, (v) => setState(() => _managed = v)),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _triSwitch('PoE', _poe, (v) => setState(() => _poe = v)),
        ];
      case 'AccessPoint':
        return [
          _field(_model, 'Model'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_speed, 'Speed (Gbps)', TextInputType.number),
        ];
      case 'Ups':
        return [
          _field(_model, 'Model'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_va, 'VA', TextInputType.number),
        ];
      case 'Other':
        return [
          _field(_model, 'Model'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_description, 'Description'),
        ];
      case 'System':
        return [
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Type'),
            items: [
              for (final t in _systemTypes)
                DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged: (v) => setState(() => _type = v),
          ),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_os, 'OS'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_cores, 'Cores', TextInputType.number),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_systemRam, 'RAM (GB)', TextInputType.number),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_ip, 'IP'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _runsOnPicker(),
        ];
      case 'Service':
        return [
          _field(_ip, 'IP'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_port, 'Port', TextInputType.number),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_protocol, 'Protocol'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _field(_url, 'URL'),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _runsOnPicker(),
        ];
      default:
        return [];
    }
  }

  Widget _runsOnPicker() {
    final candidates = (widget.store.document?.resources ?? []).where((c) {
      if (c.name == widget.resource.name) return false;
      if (widget.resource.kind == 'System') {
        return c.isHardware || c.kind == 'System';
      }
      return c.kind == 'System';
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Runs on'),
        const SizedBox(height: 8),
        for (final candidate in candidates)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _runsOn.any((name) => sameName(name, candidate.name)),
            title: Text(candidate.name, style: ScribeType.body),
            onChanged: (checked) => setState(() {
              _runsOn = [
                for (final parent in _runsOn)
                  if (!sameName(parent, candidate.name)) parent,
                if (checked == true) candidate.name,
              ];
            }),
          ),
      ],
    );
  }

  static const _cpuFields = [
    PartField('model', 'Model', PartFieldType.text),
    PartField('cores', 'Cores', PartFieldType.integer),
    PartField('threads', 'Threads', PartFieldType.integer),
  ];
  static const _gpuFields = [
    PartField('model', 'Model', PartFieldType.text),
    PartField('vram', 'VRAM (GB)', PartFieldType.integer),
  ];
  static const _driveFields = [
    PartField(
      'type',
      'Type',
      PartFieldType.choice,
      options: [
        'nvme',
        'ssd',
        'hdd',
        'sas',
        'sata',
        'usb',
        'sdcard',
        'micro-sd',
      ],
      required: true,
    ),
    PartField('size', 'Size (GB)', PartFieldType.integer),
  ];
  static const _portFields = [
    PartField(
      'type',
      'Type',
      PartFieldType.choice,
      options: [
        'rj45', 'sfp', 'sfp+', 'sfp28', 'sfp56', 'qsfp+', 'qsfp28', //
        'qsfp56', 'qsfp-dd', 'osfp', 'xfp', 'cx4', 'mgmt', 'usb',
      ],
      required: true,
    ),
    PartField('speed', 'Speed (Gbps)', PartFieldType.decimal),
    PartField(
      'count',
      'Number of ports',
      PartFieldType.integer,
      required: true,
    ),
  ];

  static String _orUnnamed(String text) => text.isEmpty ? 'No details' : text;
  static String _describeCpu(Map<String, dynamic> part) =>
      _orUnnamed(Cpu.fromJson(part).describe());
  static String _describeGpu(Map<String, dynamic> part) =>
      _orUnnamed(Gpu.fromJson(part).describe());
  static String _describeDrive(Map<String, dynamic> part) =>
      _orUnnamed(Drive.fromJson(part).describe());

  Widget _partsPanel(
    String key,
    String title,
    String partName,
    List<PartField> fields,
    String Function(Map<String, dynamic>) describe,
  ) => PartsPanel(
    title: title,
    partName: partName,
    fields: fields,
    parts: _parts[key]!,
    describe: describe,
    onChanged: (parts) => setState(() => _parts[key] = parts),
  );

  Widget _portsPanel() => PartsPanel(
    title: 'Ports',
    partName: 'port group',
    fields: _portFields,
    parts: _parts['ports']!,
    describe: (part) => PortGroup.fromJson(part).describe(),
    onChanged: (ports) => setState(() {
      final before = _parts['ports']!;
      if (ports.length > before.length) {
        _portOrigins = [..._portOrigins, null];
      } else if (ports.length < before.length) {
        final removed = Iterable<int>.generate(before.length).firstWhere(
          (i) => i >= ports.length || !identical(before[i], ports[i]),
        );
        _portOrigins = List.of(_portOrigins)..removeAt(removed);
      }
      _parts['ports'] = ports;
    }),
  );

  Widget _tagsPanel() {
    return SurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionLabel('Tags'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in _tags)
                InputChip(
                  label: Text(tag),
                  onDeleted: () => setState(() => _tags.remove(tag)),
                ),
            ],
          ),
          const SizedBox(height: ScribeSpacing.relatedGap),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _newTag,
                  decoration: const InputDecoration(hintText: 'Add tag'),
                  onSubmitted: (_) => _addTag(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Add tag',
                onPressed: _addTag,
                icon: const Icon(Icons.add_circle),
                color: ScribeColors.accent,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _addTag() {
    final tag = _newTag.text.trim();
    if (tag.isEmpty || _tags.contains(tag)) return;
    setState(() {
      _tags.add(tag);
      _newTag.clear();
    });
  }

  Widget _labelsPanel() {
    return SurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionLabel('Labels'),
          const SizedBox(height: 8),
          for (final entry in _labels.entries)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${entry.key}: ${entry.value}',
                    style: ScribeType.body,
                  ),
                ),
                IconButton(
                  tooltip: 'Remove label ${entry.key}',
                  icon: const Icon(Icons.close),
                  color: ScribeColors.tertiaryText,
                  onPressed: () => setState(() => _labels.remove(entry.key)),
                ),
              ],
            ),
          const SizedBox(height: ScribeSpacing.relatedGap),
          _labelAdder(),
        ],
      ),
    );
  }

  final TextEditingController _newLabelKey = TextEditingController();
  final TextEditingController _newLabelValue = TextEditingController();

  Widget _labelAdder() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _newLabelKey,
            decoration: const InputDecoration(hintText: 'Key'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _newLabelValue,
            decoration: const InputDecoration(hintText: 'Value'),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Add label',
          icon: const Icon(Icons.add_circle),
          color: ScribeColors.accent,
          onPressed: () {
            final key = _newLabelKey.text.trim();
            final value = _newLabelValue.text.trim();
            if (key.isEmpty || value.isEmpty) return;
            setState(() {
              _labels[key] = value;
              _newLabelKey.clear();
              _newLabelValue.clear();
            });
          },
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, [
    TextInputType type = TextInputType.text,
  ]) {
    return TextField(
      controller: controller,
      keyboardType: type,
      decoration: InputDecoration(labelText: label),
    );
  }

  Widget _triSwitch(String label, bool? value, ValueChanged<bool?> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: ScribeType.body),
      value: value ?? false,
      onChanged: onChanged,
      activeThumbColor: ScribeColors.accent,
    );
  }
}
