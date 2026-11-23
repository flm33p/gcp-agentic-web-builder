import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'picked_local_file.dart';

/// Browser DOM implementation of real `<input type="file">` picker & OS drag-and-drop.
bool get isWebFilePickerSupported => true;

Future<List<PickedLocalFile>> _readFileList(web.FileList? files) async {
  if (files == null || files.length == 0) {
    return const <PickedLocalFile>[];
  }
  final List<PickedLocalFile> result = <PickedLocalFile>[];
  for (int i = 0; i < files.length; i++) {
    final web.File? file = files.item(i);
    if (file == null) {
      continue;
    }
    final JSArrayBuffer arrayBuffer = await file.arrayBuffer().toDart;
    final Uint8List bytes = arrayBuffer.toDart.asUint8List();
    result.add(
      PickedLocalFile(
        name: file.name,
        mimeType: file.type,
        bytes: bytes,
      ),
    );
  }
  return result;
}

Future<List<PickedLocalFile>> pickLocalFiles({
  String accept =
      '.pdf,.md,.txt,.csv,.json,.png,.jpg,.jpeg,.webp,.mp4,.webm,.mov,image/*,video/*,application/pdf,text/csv,application/json',
  bool multiple = true,
}) async {
  final Completer<List<PickedLocalFile>> completer =
      Completer<List<PickedLocalFile>>();
  final web.HTMLInputElement input =
      web.document.createElement('input') as web.HTMLInputElement;
  input.type = 'file';
  input.multiple = multiple;
  input.accept = accept;
  input.style.display = 'none';

  bool settled = false;
  late web.EventListener onChange;
  late web.EventListener onCancel;
  late web.EventListener onWindowFocus;

  void cleanup() {
    input.removeEventListener('change', onChange);
    input.removeEventListener('cancel', onCancel);
    web.window.removeEventListener('focus', onWindowFocus);
    input.remove();
  }

  onChange = (web.Event _) {
    if (settled) {
      return;
    }
    settled = true;
    final web.FileList? fileList = input.files;
    _readFileList(fileList).then((List<PickedLocalFile> picked) {
      cleanup();
      if (!completer.isCompleted) {
        completer.complete(picked);
      }
    }).catchError((Object error, StackTrace st) {
      cleanup();
      if (!completer.isCompleted) {
        completer.completeError(error, st);
      }
    });
  }.toJS;

  onCancel = (web.Event _) {
    if (settled) {
      return;
    }
    settled = true;
    cleanup();
    if (!completer.isCompleted) {
      completer.complete(const <PickedLocalFile>[]);
    }
  }.toJS;

  onWindowFocus = (web.Event _) {
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (!settled) {
        settled = true;
        cleanup();
        if (!completer.isCompleted) {
          completer.complete(const <PickedLocalFile>[]);
        }
      }
    });
  }.toJS;

  input.addEventListener('change', onChange);
  input.addEventListener('cancel', onCancel);
  web.window.addEventListener('focus', onWindowFocus);
  web.document.body?.append(input);
  input.click();

  return completer.future;
}

VoidCallback? registerBrowserFileDropHandlers({
  required ValueChanged<bool> onHoverChanged,
  required ValueChanged<List<PickedLocalFile>> onFilesDropped,
}) {
  late final web.EventListener onDragOver;
  late final web.EventListener onDragLeave;
  late final web.EventListener onDrop;

  onDragOver = (web.Event event) {
    event.preventDefault();
    onHoverChanged(true);
  }.toJS;

  onDragLeave = (web.Event event) {
    event.preventDefault();
    onHoverChanged(false);
  }.toJS;

  onDrop = (web.Event event) {
    event.preventDefault();
    onHoverChanged(false);
    final web.DragEvent dragEvent = event as web.DragEvent;
    final web.FileList? files = dragEvent.dataTransfer?.files;
    if (files != null && files.length > 0) {
      _readFileList(files).then((List<PickedLocalFile> dropped) {
        if (dropped.isNotEmpty) {
          onFilesDropped(dropped);
        }
      });
    }
  }.toJS;

  web.window.addEventListener('dragover', onDragOver);
  web.window.addEventListener('dragleave', onDragLeave);
  web.window.addEventListener('drop', onDrop);

  return () {
    web.window.removeEventListener('dragover', onDragOver);
    web.window.removeEventListener('dragleave', onDragLeave);
    web.window.removeEventListener('drop', onDrop);
  };
}
