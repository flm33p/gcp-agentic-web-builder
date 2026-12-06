import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// Single-instance interactive HTML iframe viewer for Flutter Web live effect previews.
class WebIframeView extends StatefulWidget {
  const WebIframeView({
    super.key,
    required this.url,
    required this.fallbackTitle,
    required this.fallbackSubtitle,
    this.height = 180,
  });

  final String url;
  final String fallbackTitle;
  final String fallbackSubtitle;
  final double height;

  @override
  State<WebIframeView> createState() => _WebIframeViewState();
}

class _WebIframeViewState extends State<WebIframeView> {
  static final Set<String> _registeredViewTypes = <String>{};

  String _viewTypeFor(String url) {
    final int code = url.hashCode & 0x7fffffff;
    return 'awb-fx-preview-$code-${url.length}';
  }

  void _ensureRegistered(String viewType, String url) {
    if (_registeredViewTypes.contains(viewType)) {
      return;
    }
    _registeredViewTypes.add(viewType);
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
      final web.HTMLIFrameElement iframe = web.HTMLIFrameElement()
        ..src = url
        ..title = widget.fallbackTitle
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.borderRadius = '10px'
        ..style.backgroundColor = 'transparent';
      iframe.setAttribute('sandbox', 'allow-scripts allow-same-origin');
      iframe.setAttribute('loading', 'lazy');
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    final String viewType = _viewTypeFor(widget.url);
    _ensureRegistered(viewType, widget.url);
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: HtmlElementView(
          key: ValueKey<String>(viewType),
          viewType: viewType,
        ),
      ),
    );
  }
}
