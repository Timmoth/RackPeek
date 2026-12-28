import 'package:flutter/material.dart';

import '../design.dart';
import '../models/addresses.dart';
import '../models/inventory.dart';
import '../state/inventory_store.dart';
import 'links.dart';
import 'resource_detail_screen.dart';

class SubnetsScreen extends StatefulWidget {
  const SubnetsScreen({super.key, required this.store});

  final InventoryStore store;

  @override
  State<SubnetsScreen> createState() => _SubnetsScreenState();
}

class _SubnetsScreenState extends State<SubnetsScreen> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final document = widget.store.document;
        final subnets = document == null
            ? const <Subnet>[]
            : subnetsOf(document, filter: _filter);
        return Scaffold(
          appBar: AppBar(title: const Text('Subnets')),
          body: ScribeSheet(
            children: [
              TextField(
                autocorrect: false,
                onChanged: (value) => setState(() => _filter = value),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search IPs, names or :port',
                ),
              ),
              if (subnets.isEmpty)
                SurfacePanel(
                  child: Text(
                    _filter.trim().isEmpty
                        ? 'Add an IP address to a system or service to see it '
                              'here.'
                        : 'Nothing matches.',
                    style: context.type.body,
                  ),
                ),
              for (final subnet in subnets) _panel(context, subnet),
            ],
          ),
        );
      },
    );
  }

  Widget _panel(BuildContext context, Subnet subnet) {
    final nextFree = subnet.nextFree;
    return SurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(subnet.name, style: context.type.title),
          if (nextFree != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Next address not in RackPeek: $nextFree',
                    style: context.type.metadata,
                  ),
                ),
                IconButton(
                  tooltip: 'Copy $nextFree',
                  icon: const Icon(Icons.copy, size: 20),
                  color: context.colors.tertiaryText,
                  onPressed: () => copyText(context, nextFree),
                ),
              ],
            ),
          for (final MapEntry(key: ip, value: resources)
              in subnet.addresses.entries) ...[
            Divider(color: context.colors.separator),
            Text(ip, style: context.type.body),
            for (final resource in resources) _resource(context, resource),
          ],
        ],
      ),
    );
  }

  Widget _resource(BuildContext context, Resource resource) {
    final port = resource.network?.port;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                ResourceDetailScreen(store: widget.store, name: resource.name),
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: ScribeSpacing.minTarget),
          child: Row(
            children: [
              Icon(resource.glyph, size: 18, color: context.colors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  port == null ? resource.name : '${resource.name} :$port',
                  style: context.type.body.copyWith(
                    color: context.colors.accentText,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
