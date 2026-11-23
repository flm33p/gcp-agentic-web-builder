import 'package:flutter/material.dart';

import 'app.dart';

void main() {
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        color: const Color(0xFF101319),
        padding: const EdgeInsets.all(24),
        alignment: Alignment.center,
        child: SingleChildScrollView(
          child: Text(
            'Error UI Flutter:\n${details.exceptionAsString()}\n\n${details.stack ?? ''}',
            style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13),
          ),
        ),
      ),
    );
  };
  runApp(const AdminPanelApp());
}
