import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/inventory.dart';
import '../models/inventory_change.dart';
import 'inventory_yaml.dart';

List<String> serverUrlCandidates(String address) {
  final input = address.trim();
  if (input.isEmpty) return const [];

  final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(input);
  final prefixes = hasScheme ? const [''] : const ['https://', 'http://'];
  final candidates = <String>[];

  for (final prefix in prefixes) {
    final uri = Uri.tryParse('$prefix$input');
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      continue;
    }

    final normalized = uri
        .replace(path: uri.path.replaceAll(RegExp(r'/+$'), ''))
        .toString()
        .replaceAll(RegExp(r'/+$'), '');
    if (!candidates.contains(normalized)) candidates.add(normalized);
  }

  return candidates;
}

class ApiStatus {
  const ApiStatus({required this.apiVersion, required this.appVersion});

  final String apiVersion;
  final String appVersion;

  factory ApiStatus.fromJson(Map<String, dynamic> json) => ApiStatus(
    apiVersion: json['apiVersion']?.toString() ?? '',
    appVersion: json['appVersion']?.toString() ?? '',
  );
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode = 0});
  final String message;
  final int statusCode;

  /// The server understood the request and refused it, so sending the same
  /// thing again will not help.
  bool get isRejection => const {400, 404, 409, 422}.contains(statusCode);

  @override
  String toString() => message;
}

/// Talks to a RackPeek server. Reads and field edits use the inventory REST
/// API. Deleting, renaming and connecting go through the server's `/mcp`
/// endpoint, the only place it offers them; it takes the same API key.
class RackPeekApi {
  RackPeekApi({
    required this.baseUrl,
    required this.apiKey,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final String apiKey;
  final http.Client _client;

  Map<String, String> get _headers => {'X-Api-Key': apiKey};

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  Future<InventoryDocument> getDocument() async {
    final json = await _getJson('/api/inventory');
    try {
      return InventoryDocument.fromJson(json);
    } on TypeError {
      throw ApiException(
        'The server sent an inventory the app could not read.',
      );
    }
  }

  Future<ApiStatus> getStatus() async {
    final response = await _send(
      () =>
          _client.get(_uri('/api/status')).timeout(const Duration(seconds: 5)),
    );
    if (response.statusCode != 200) {
      throw ApiException(
        'No RackPeek API found at this address (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    try {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final status = ApiStatus.fromJson(json);
      if (status.apiVersion.isEmpty) {
        throw const FormatException('Missing API version.');
      }
      return status;
    } on FormatException {
      throw ApiException('The server returned an invalid API status response.');
    } on TypeError {
      throw ApiException('The server returned an invalid API status response.');
    }
  }

  Future<Map<String, dynamic>> getSummary() async {
    return _getJson('/api/inventory/summary');
  }

  Future<List<Map<String, dynamic>>> search(
    String query, {
    int max = 20,
  }) async {
    final json = await _getJson('/api/inventory/search', {
      'q': query,
      'max': '$max',
    });
    return (json['matches'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<void> upsert(Map<String, dynamic> document) =>
      _import({'json': document, 'mode': 'Merge'});

  Future<void> _import(Map<String, dynamic> body) async {
    final response = await _send(
      () => _client.post(
        _uri('/api/inventory'),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({...body, 'dryRun': false}),
      ),
    );
    _decode(response);
  }

  Future<void> send(InventoryChange change) async {
    switch (change) {
      case EditChange():
        await _sendEdit(change);
      case DeleteChange():
        try {
          await _callTool('delete_resource', {'name': change.name});
        } on ApiException catch (e) {
          if (!e.isRejection || await _exists(change.name)) rethrow;
        }
      case RenameChange():
        try {
          await _callTool('rename_resource', {
            'name': change.name,
            'newName': change.newName,
          });
        } on ApiException catch (e) {
          if (!e.isRejection ||
              await _exists(change.name) ||
              !await _exists(change.newName)) {
            rethrow;
          }
        }
      case ConnectChange(:final connection):
        await _callTool('add_connection', {
          'resourceA': connection.a.resource,
          'portGroupA': connection.a.portGroup,
          'portIndexA': connection.a.portIndex,
          'resourceB': connection.b.resource,
          'portGroupB': connection.b.portGroup,
          'portIndexB': connection.b.portIndex,
          if (connection.label != null) 'label': connection.label,
          if (connection.notes != null) 'notes': connection.notes,
        });
      case DisconnectChange(:final connection):
        await _callTool('remove_connection', {
          'resource': connection.a.resource,
          'portGroup': connection.a.portGroup,
          'portIndex': connection.a.portIndex,
        });
    }
  }

  Future<bool> _exists(String name) async =>
      (await getDocument()).byName(name) != null;

  /// Merging cannot empty a field, so an edit that clears something swaps in
  /// the server's latest copy of that one resource with the edit applied.
  ///
  /// The swap is sent as YAML: servers up to at least 2.4.0 drop every stored
  /// connection when a JSON replacement leaves the connections out.
  Future<void> _sendEdit(EditChange change) async {
    if (change.clear.isNotEmpty) {
      final latest = await getDocument();
      if (latest.byName(change.name) != null) {
        final edited = latest.withChanges([change]).toJson();
        final replacement = InventoryDocument.fromJson({
          'version': latest.version,
          'resources': [findResource(edited, change.name)],
        });
        return _import({
          'yaml': inventoryToYaml(replacement),
          'mode': 'Replace',
        });
      }
    }
    await upsert({
      'version': InventoryDocument.currentVersion,
      'resources': [change.patch],
    });
  }

  Future<void> _callTool(String name, Map<String, dynamic> arguments) async {
    final response = await _send(
      () => _client.post(
        _uri('/mcp'),
        headers: {
          ..._headers,
          'Content-Type': 'application/json',
          'Accept': 'application/json, text/event-stream',
        },
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/call',
          'params': {'name': name, 'arguments': arguments},
        }),
      ),
    );
    if (response.statusCode == 404 || response.statusCode == 405) {
      throw ApiException(
        'This server is too old for this change. Update RackPeek to 2.3.0 or later.',
        statusCode: 404,
      );
    }
    if (response.statusCode != 200) _decode(response);

    final Map<String, dynamic> message;
    try {
      final text = utf8.decode(response.bodyBytes);
      final data = const LineSplitter()
          .convert(text)
          .where((line) => line.startsWith('data:'))
          .map((line) => line.substring(5));
      message =
          jsonDecode(data.isEmpty ? text : data.last) as Map<String, dynamic>;
    } on FormatException {
      throw ApiException('The server sent a reply the app could not read.');
    }
    final result = message['result'] as Map<String, dynamic>?;
    if (result != null && result['isError'] != true) return;

    final content = result?['content'] as List<dynamic>? ?? const [];
    final detail = content.isNotEmpty
        ? content.first['text']?.toString()
        : (message['error'] as Map<String, dynamic>?)?['message']?.toString();
    throw ApiException(
      (detail ?? 'The server refused this change.').replaceFirst(
        RegExp(r"^An error occurred invoking '\w+': "),
        '',
      ),
      statusCode: 422,
    );
  }

  Future<Map<String, dynamic>> _getJson(
    String path, [
    Map<String, String>? query,
  ]) async {
    final response = await _send(
      () => _client.get(_uri(path, query), headers: _headers),
    );
    return _decode(response);
  }

  Future<http.Response> _send(Future<http.Response> Function() send) async {
    try {
      return await send().timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw ApiException('The server did not respond in time.');
    } on Exception catch (e) {
      throw ApiException('Cannot reach the server: $e');
    }
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic>? parsed;
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic>) parsed = body;
    } on FormatException {
      // fall through to status-based message
    }

    if (response.statusCode == 200 && parsed != null) return parsed;

    final serverError = parsed?['error'] as String?;
    switch (response.statusCode) {
      case 401:
        throw ApiException(
          'Unauthorized — check the API key.',
          statusCode: 401,
        );
      case 503:
        throw ApiException(
          'The server has no API key configured (RPK_API_KEY).',
          statusCode: 503,
        );
      default:
        throw ApiException(
          serverError ?? 'Request failed (${response.statusCode}).',
          statusCode: response.statusCode,
        );
    }
  }
}
