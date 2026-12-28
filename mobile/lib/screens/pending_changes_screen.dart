import 'package:flutter/material.dart';

import '../design.dart';
import '../models/inventory_change.dart';
import '../state/inventory_store.dart';

class PendingChangesScreen extends StatelessWidget {
  const PendingChangesScreen({super.key, required this.store});

  final InventoryStore store;

  Future<void> _discard(BuildContext context, InventoryChange change) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard this change?'),
        content: Text(
          '"${change.describe()}" has not reached the server. '
          'Discarding it removes it from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (confirmed == true) await store.discardChange(change);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.colors.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Waiting to sync'),
      ),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) => ScribeSheet(
          children: [
            Text(
              store.hasPendingChanges
                  ? 'These changes are saved on this device and are sent to the '
                        'server in order.'
                  : 'Everything has reached the server.',
              style: context.type.body,
            ),
            if (store.hasPendingChanges)
              SurfacePanel(
                child: Column(
                  children: [
                    for (final change in store.pendingChanges)
                      Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    change.describe(),
                                    style: context.type.body,
                                  ),
                                  if (change.error case final error?)
                                    Text(
                                      'Not accepted: $error',
                                      style: context.type.metadata.copyWith(
                                        color: context.colors.danger,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _discard(context, change),
                            child: const Text('Discard'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            if (store.hasPendingChanges)
              ScribeAction(
                label: 'Sync now',
                busy: store.isRefreshing || store.busy,
                onPressed: store.refresh,
              ),
          ],
        ),
      ),
    );
  }
}
