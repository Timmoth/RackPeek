import 'package:flutter/material.dart';

import '../data/inventory_files.dart';
import '../data/inventory_mermaid.dart';
import '../design.dart';
import '../state/inventory_store.dart';
import 'mermaid_view.dart';

class DiagramScreen extends StatefulWidget {
  const DiagramScreen({
    super.key,
    required this.store,
    required this.files,
    this.viewBuilder = _mermaidView,
  });

  final InventoryStore store;
  final InventoryFiles files;
  final Widget Function(String source, String label) viewBuilder;

  static Widget _mermaidView(String source, String label) =>
      MermaidView(source: source, label: label);

  @override
  State<DiagramScreen> createState() => _DiagramScreenState();
}

class _DiagramScreenState extends State<DiagramScreen> {
  bool _logical = false;

  String? get _source {
    final document = widget.store.document;
    if (document == null) return null;
    return _logical ? logicalMermaid(document) : physicalMermaid(document);
  }

  Future<void> _share(String source) async {
    final messenger = ScaffoldMessenger.of(context);
    final size = MediaQuery.sizeOf(context);
    try {
      await widget.files.share(
        _logical ? 'rackpeek-logical.mmd' : 'rackpeek-topology.mmd',
        source,
        Rect.fromLTWH(size.width / 2, size.height / 2, 1, 1),
      );
    } on Exception catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not share the diagram: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final source = _source;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Diagram'),
            actions: [
              IconButton(
                tooltip: 'Share as Mermaid',
                icon: const Icon(Icons.ios_share),
                onPressed: source == null ? null : () => _share(source),
              ),
            ],
          ),
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ScribeSpacing.screenMargin,
                    vertical: ScribeSpacing.relatedGap,
                  ),
                  child: Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: FilterPill(
                          label: 'Physical',
                          selected: !_logical,
                          onTap: () => setState(() => _logical = false),
                        ),
                      ),
                      Expanded(
                        child: FilterPill(
                          label: 'Logical',
                          selected: _logical,
                          onTap: () => setState(() => _logical = true),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: source == null
                      ? Padding(
                          padding: const EdgeInsets.all(
                            ScribeSpacing.screenMargin,
                          ),
                          child: Text(
                            _logical
                                ? 'Add a system with an IP address to see it '
                                      'here with its services.'
                                : 'Add hardware to see it here with its '
                                      'connections.',
                            style: context.type.body,
                          ),
                        )
                      : widget.viewBuilder(
                          source,
                          _logical
                              ? 'Diagram of systems and services'
                              : 'Diagram of hardware and connections',
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
