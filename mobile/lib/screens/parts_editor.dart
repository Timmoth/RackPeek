import 'package:flutter/material.dart';

import '../design.dart';

enum PartFieldType { text, integer, decimal, choice }

class PartField {
  const PartField(
    this.key,
    this.label,
    this.type, {
    this.options = const [],
    this.required = false,
  });

  final String key;
  final String label;
  final PartFieldType type;
  final List<String> options;
  final bool required;
}

/// A list of hardware parts of one kind, each edited in a small form.
class PartsPanel extends StatelessWidget {
  const PartsPanel({
    super.key,
    required this.title,
    required this.partName,
    required this.fields,
    required this.parts,
    required this.describe,
    required this.onChanged,
  });

  final String title;
  final String partName;
  final List<PartField> fields;
  final List<Map<String, dynamic>> parts;
  final String Function(Map<String, dynamic> part) describe;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  Future<void> _edit(BuildContext context, [int? index]) async {
    final part = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PartDialog(
        title: index == null ? 'Add $partName' : 'Edit $partName',
        fields: fields,
        initial: index == null ? const {} : parts[index],
      ),
    );
    if (part == null) return;
    final next = List.of(parts);
    index == null ? next.add(part) : next[index] = part;
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return SurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(title),
          for (var i = 0; i < parts.length; i++)
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _edit(context, i),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: ScribeSpacing.minTarget,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          describe(parts[i]),
                          style: context.type.body,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Edit $partName ${i + 1}',
                  icon: const Icon(Icons.edit_outlined),
                  color: context.colors.accentText,
                  onPressed: () => _edit(context, i),
                ),
                IconButton(
                  tooltip: 'Remove $partName ${i + 1}',
                  icon: const Icon(Icons.close),
                  color: context.colors.tertiaryText,
                  onPressed: () => onChanged(List.of(parts)..removeAt(i)),
                ),
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _edit(context),
              icon: const Icon(Icons.add_circle),
              label: Text('Add $partName'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PartDialog extends StatefulWidget {
  const _PartDialog({
    required this.title,
    required this.fields,
    required this.initial,
  });

  final String title;
  final List<PartField> fields;
  final Map<String, dynamic> initial;

  @override
  State<_PartDialog> createState() => _PartDialogState();
}

class _PartDialogState extends State<_PartDialog> {
  final _form = GlobalKey<FormState>();
  late final Map<String, dynamic> _values = Map.of(widget.initial);

  void _submit() {
    if (!_form.currentState!.validate()) return;
    _form.currentState!.save();
    Navigator.of(context).pop(_values);
  }

  String? _validate(PartField field, String? input) {
    final text = input?.trim() ?? '';
    if (text.isEmpty) {
      return field.required ? '${field.label} is required.' : null;
    }
    final value = _parse(field, text);
    if (value == null || (value is num && value < 0)) {
      return field.type == PartFieldType.integer
          ? 'Enter a whole number.'
          : 'Enter a number.';
    }
    return null;
  }

  Object? _parse(PartField field, String text) => switch (field.type) {
    PartFieldType.integer => int.tryParse(text),
    PartFieldType.decimal => double.tryParse(text),
    _ => text,
  };

  void _save(PartField field, String? input) {
    final text = input?.trim() ?? '';
    text.isEmpty
        ? _values.remove(field.key)
        : _values[field.key] = _parse(field, text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final field in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(top: ScribeSpacing.relatedGap),
                  child: _input(field),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Done')),
      ],
    );
  }

  Widget _input(PartField field) {
    final initial = widget.initial[field.key];
    if (field.type == PartFieldType.choice) {
      return DropdownButtonFormField<String>(
        initialValue: initial as String?,
        decoration: InputDecoration(labelText: field.label),
        items: [
          for (final option in {...field.options, ?initial})
            DropdownMenuItem(value: option, child: Text(option)),
        ],
        onChanged: (_) {},
        validator: (value) => _validate(field, value),
        onSaved: (value) => _save(field, value),
      );
    }
    return TextFormField(
      initialValue: initial is double && initial == initial.roundToDouble()
          ? initial.toStringAsFixed(0)
          : initial?.toString(),
      autocorrect: false,
      keyboardType: field.type == PartFieldType.text
          ? TextInputType.text
          : TextInputType.numberWithOptions(
              decimal: field.type == PartFieldType.decimal,
            ),
      decoration: InputDecoration(labelText: field.label),
      validator: (value) => _validate(field, value),
      onSaved: (value) => _save(field, value),
    );
  }
}
