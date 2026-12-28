import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/api_client.dart';
import '../data/settings_store.dart';
import '../design.dart';
import '../models/inventory.dart';
import '../models/inventory_change.dart';
import '../state/inventory_store.dart';
import 'home_shell.dart';
import 'privacy_policy_screen.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key, required this.settings, this.httpClient});

  final SettingsStore settings;
  final http.Client? httpClient;

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  final _baseUrl = TextEditingController();
  final _apiKey = TextEditingController();
  late final http.Client _client = widget.httpClient ?? http.Client();
  Timer? _probeTimer;
  int _probeToken = 0;
  bool _busy = false;
  bool _probing = false;
  bool _showApiKey = false;
  bool _statusUnavailable = false;
  String? _error;
  String? _reachabilityError;
  ApiStatus? _serverStatus;

  @override
  void dispose() {
    _probeTimer?.cancel();
    _baseUrl.dispose();
    _apiKey.dispose();
    if (widget.httpClient == null) _client.close();
    super.dispose();
  }

  void _onAddressChanged(String value) {
    _probeTimer?.cancel();
    final token = ++_probeToken;
    final canProbe = serverUrlCandidates(value).isNotEmpty;
    setState(() {
      _probing = canProbe;
      _serverStatus = null;
      _statusUnavailable = false;
      _reachabilityError = null;
      _error = null;
    });
    if (!canProbe) return;

    _probeTimer = Timer(const Duration(milliseconds: 600), () {
      _checkAddress(value, token);
    });
  }

  Future<({String baseUrl, ApiStatus? status})> _probeAddress(
    String address,
  ) async {
    final candidates = serverUrlCandidates(address);
    if (candidates.isEmpty) {
      throw ApiException('Enter a server address, optionally with a port.');
    }

    ApiException? lastError;
    for (final candidate in candidates) {
      try {
        final status = await RackPeekApi(
          baseUrl: candidate,
          apiKey: '',
          client: _client,
        ).getStatus();
        return (baseUrl: candidate, status: status);
      } on ApiException catch (e) {
        if (e.statusCode == 404) {
          return (baseUrl: candidate, status: null);
        }
        lastError = e;
      }
    }
    throw lastError ?? ApiException('Could not reach a RackPeek server.');
  }

  Future<void> _checkAddress(String address, int token) async {
    try {
      final result = await _probeAddress(address);
      if (!mounted || token != _probeToken) return;
      setState(() {
        _serverStatus = result.status;
        _statusUnavailable = result.status == null;
        _reachabilityError = null;
        _probing = false;
      });
    } on ApiException catch (e) {
      if (!mounted || token != _probeToken) return;
      setState(() {
        _reachabilityError = e.message;
        _serverStatus = null;
        _statusUnavailable = false;
        _probing = false;
      });
    }
  }

  Future<void> _connect() async {
    final address = _baseUrl.text.trim();
    final apiKey = _apiKey.text.trim();

    if (serverUrlCandidates(address).isEmpty) {
      setState(
        () => _error = 'Enter a server address, optionally with a port.',
      );
      return;
    }
    if (apiKey.isEmpty) {
      setState(() => _error = 'Enter the API key (RPK_API_KEY on the server).');
      return;
    }

    _probeTimer?.cancel();
    final token = ++_probeToken;
    setState(() {
      _busy = true;
      _probing = true;
      _error = null;
      _reachabilityError = null;
    });

    try {
      final result = await _probeAddress(address);
      if (!mounted || token != _probeToken) return;
      setState(() {
        _serverStatus = result.status;
        _statusUnavailable = result.status == null;
        _probing = false;
      });

      final api = RackPeekApi(
        baseUrl: result.baseUrl,
        apiKey: apiKey,
        client: _client,
      );
      await api.getSummary();
      final shouldContinue = await _resolveLocalChanges(api, result.baseUrl);
      if (shouldContinue != true) return;
      await widget.settings.save(result.baseUrl, apiKey);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => HomeShell(
            settings: widget.settings,
            baseUrl: result.baseUrl,
            apiKey: apiKey,
            httpClient: widget.httpClient,
          ),
        ),
        (route) => false,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _probing = false;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _resolveLocalChanges(RackPeekApi api, String baseUrl) async {
    final state = await widget.settings.loadOfflineState();
    var pending = InventoryStore.readPendingChanges(state);

    if (pending.isNotEmpty) {
      if (!mounted) return false;
      final deleted = pending.whereType<DeleteChange>().map((c) => c.name);
      final choice = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Local changes found'),
          content: Text(
            [
              '${counted(pending.length, 'change')} saved on this phone. '
                  'Upload them to $baseUrl, or discard them and use the '
                  'server inventory?',
              if (deleted.isNotEmpty)
                'Uploading also deletes ${deleted.join(', ')} from the server.',
              'Discarding cannot be undone. To keep a copy, cancel and export '
                  'the inventory from Settings first.',
            ].join('\n\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, null),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Discard local changes'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Upload to server'),
            ),
          ],
        ),
      );
      if (choice == null) return null;
      if (!choice) pending = [];
    }

    final serverDocument = await api.getDocument();
    await widget.settings.saveOfflineState({
      'document': serverDocument.toJson(),
      'pendingChanges': [for (final change in pending) change.toJson()],
      'lastSyncedAt': DateTime.now().toIso8601String(),
    });
    return true;
  }

  Widget _reachabilityIndicator() {
    if (_probing) {
      return const Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 10),
          Expanded(child: Text('Checking server…')),
        ],
      );
    }

    if (_serverStatus case final status?) {
      return Row(
        children: [
          Icon(Icons.check_circle, color: context.colors.success, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Server reachable · API v${status.apiVersion} · ${status.appVersion}',
              style: TextStyle(color: context.colors.success),
            ),
          ),
        ],
      );
    }

    if (_statusUnavailable) {
      return Row(
        children: [
          Icon(
            Icons.info_outline,
            color: context.colors.secondaryText,
            size: 18,
          ),
          SizedBox(width: 8),
          Expanded(child: Text('Server reachable · API version unavailable')),
        ],
      );
    }

    if (_reachabilityError case final message?) {
      return Row(
        children: [
          Icon(Icons.error_outline, color: context.colors.danger, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: context.colors.danger),
            ),
          ),
        ],
      );
    }

    return Text(
      'HTTPS is tried first; HTTP is used if TLS is unavailable.',
      style: context.type.metadata,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ScribeSheet(
        children: [
          const SizedBox(height: 32),
          const Center(child: Wordmark()),
          Text(
            'Your infrastructure, in your pocket. Connect to a RackPeek server '
            'or skip to build and manage a local inventory.',
            textAlign: TextAlign.center,
            style: context.type.body,
          ),
          SurfacePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionLabel('Server'),
                const SizedBox(height: ScribeSpacing.relatedGap),
                TextField(
                  controller: _baseUrl,
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  onChanged: _onAddressChanged,
                  decoration: const InputDecoration(
                    hintText: '192.168.1.10:8080 or server.example.com',
                    labelText: 'Server address',
                  ),
                ),
                const SizedBox(height: ScribeSpacing.relatedGap),
                _reachabilityIndicator(),
                const SizedBox(height: ScribeSpacing.majorSectionGap),
                const SectionLabel('API key'),
                const SizedBox(height: ScribeSpacing.relatedGap),
                TextField(
                  controller: _apiKey,
                  enabled: !_busy,
                  keyboardType: TextInputType.visiblePassword,
                  obscureText: !_showApiKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'API key',
                    helperText: 'Stored securely on this device.',
                    suffixIcon: IconButton(
                      tooltip: _showApiKey ? 'Hide API key' : 'Show API key',
                      onPressed: () =>
                          setState(() => _showApiKey = !_showApiKey),
                      icon: Icon(
                        _showApiKey ? Icons.visibility_off : Icons.visibility,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: ScribeSpacing.majorSectionGap),
                ScribeAction(
                  label: 'Connect',
                  busy: _busy,
                  onPressed: _connect,
                ),
                const SizedBox(height: ScribeSpacing.relatedGap),
                ScribeAction(
                  label: 'Skip and use offline',
                  secondary: true,
                  busy: _busy,
                  onPressed: _useOffline,
                ),
              ],
            ),
          ),
          if (_error != null) InlineNotice(message: _error!, isError: true),
          Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
              ),
              child: const Text('Privacy policy'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _useOffline() async {
    await widget.settings.useLocalMode();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => HomeShell(settings: widget.settings)),
    );
  }
}
