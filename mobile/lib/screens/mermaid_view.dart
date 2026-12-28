import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../design.dart';

/// Draws a diagram with the Mermaid copy bundled in the app. The page has no
/// network access.
class MermaidView extends StatefulWidget {
  const MermaidView({super.key, required this.source, required this.label});

  final String source;
  final String label;

  @override
  State<MermaidView> createState() => _MermaidViewState();
}

class _MermaidViewState extends State<MermaidView> {
  static const _page = 'assets/diagram/diagram.html';

  final _controller = WebViewController();
  bool _ready = false;
  bool _drawing = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller.setBackgroundColor(const Color(0xFF18181B));
      await _controller.addJavaScriptChannel(
        'Diagram',
        onMessageReceived: (message) => _finish(message.message != 'drawn'),
      );
      await _controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              request.url.startsWith('file:') && request.url.endsWith(_page)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (_) {
            if (_ready) return;
            _ready = true;
            _draw();
          },
        ),
      );
      await _controller.loadFlutterAsset(_page);
    } on Exception {
      _finish(true);
    }
  }

  @override
  void didUpdateWidget(MermaidView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source == widget.source) return;
    _drawing = true;
    if (_ready) _draw();
  }

  Future<void> _draw() async {
    try {
      final arguments = [
        widget.source,
        widget.label,
        await rootBundle.loadString('assets/diagram/elk-chunk.mjs'),
        await rootBundle.loadString('assets/diagram/elk-render.mjs'),
      ].map(jsonEncode).join(',');
      await _controller.runJavaScript('void draw($arguments)');
    } on Exception {
      _finish(true);
    }
  }

  void _finish(bool failed) {
    if (!mounted) return;
    setState(() {
      _drawing = false;
      _failed = failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Padding(
        padding: EdgeInsets.all(ScribeSpacing.screenMargin),
        child: Text(
          'This diagram could not be drawn. You can still share it as Mermaid.',
          style: ScribeType.body,
        ),
      );
    }
    return Stack(
      children: [
        WebViewWidget(controller: _controller),
        if (_drawing) const Center(child: CircularProgressIndicator()),
      ],
    );
  }
}
