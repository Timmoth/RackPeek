import 'package:flutter/material.dart';

import '../data/inventory_files.dart';
import '../data/inventory_yaml.dart';
import '../models/inventory.dart';
import '../state/inventory_store.dart';

Future<void> exportInventory(
  BuildContext context,
  InventoryStore store,
  InventoryFiles files,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final size = MediaQuery.sizeOf(context);
  final date = DateTime.now().toIso8601String().substring(0, 10);
  try {
    await files.share(
      'rackpeek-$date.yaml',
      inventoryToYaml(store.document!),
      Rect.fromLTWH(size.width / 2, size.height / 2, 1, 1),
    );
  } on Exception catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not export the inventory: $error')),
    );
  }
}

Future<void> importInventory(
  BuildContext context,
  InventoryStore store,
  InventoryFiles files,
) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String message) =>
      messenger.showSnackBar(SnackBar(content: Text(message)));

  final ImportPlan plan;
  try {
    final text = await files.pick();
    if (text == null) return;
    plan = planImport(text, store.document!);
  } on ImportException catch (error) {
    say(error.message);
    return;
  } on FormatException {
    say('This is not a text file.');
    return;
  } on Exception catch (error) {
    say('Could not open the file: $error');
    return;
  }
  if (!context.mounted) return;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(plan.changes.isEmpty ? 'Nothing to import' : 'Import file?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${plan.added} new, ${plan.updated} updated, '
              '${counted(plan.connections, 'connection')}.',
            ),
            const SizedBox(height: 8),
            Text(
              store.isLocalMode
                  ? 'Nothing already on this device is removed.'
                  : 'Changes are sent to your server. Nothing is removed.',
            ),
            if (plan.skipped.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Skipped:\n${plan.skipped.join('\n')}'),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(plan.changes.isEmpty ? 'Close' : 'Cancel'),
        ),
        if (plan.changes.isNotEmpty)
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Import'),
          ),
      ],
    ),
  );
  if (confirmed != true) return;
  await store.applyAll(plan.changes);
  say('Imported ${counted(plan.added + plan.updated, 'resource')}.');
}
