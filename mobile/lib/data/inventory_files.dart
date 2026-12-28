import 'dart:convert';
import 'dart:ui';

import 'package:file_selector/file_selector.dart';
import 'package:share_plus/share_plus.dart';

abstract interface class InventoryFiles {
  /// Hands the file to the system share sheet, to save or send.
  Future<void> share(String fileName, String contents, Rect origin);

  /// Text of a file the user picks, or null if they cancel.
  Future<String?> pick();
}

class DeviceInventoryFiles implements InventoryFiles {
  const DeviceInventoryFiles();

  @override
  Future<void> share(String fileName, String contents, Rect origin) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(utf8.encode(contents), mimeType: 'text/plain'),
        ],
        fileNameOverrides: [fileName],
        sharePositionOrigin: origin,
      ),
    );
  }

  @override
  Future<String?> pick() async {
    final file = await openFile();
    if (file == null) return null;
    return utf8.decode(await file.readAsBytes());
  }
}
