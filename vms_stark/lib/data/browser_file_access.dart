import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'file_access.dart';

/// [FileAccess] in the browser: the system file picker, and downloads through a temporary link.
class BrowserFileAccess implements FileAccess {
  @override
  Future<PickedFile?> pick() {
    final done = Completer<PickedFile?>();
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = '.pdf,.jpg,.jpeg,.png';
    input.addEventListener(
        'change',
        ((web.Event _) async {
          final file = input.files?.item(0);
          if (file == null) {
            if (!done.isCompleted) done.complete(null);
            return;
          }
          try {
            final buffer = await file.arrayBuffer().toDart;
            if (!done.isCompleted) done.complete(PickedFile(file.name, buffer.toDart.asUint8List()));
          } catch (e) {
            if (!done.isCompleted) done.completeError(e);
          }
        }).toJS);
    input.addEventListener(
        'cancel',
        ((web.Event _) {
          if (!done.isCompleted) done.complete(null);
        }).toJS);
    input.click();
    return done.future;
  }

  @override
  void save(String name, Uint8List bytes) {
    // octet-stream: the browser saves the file and never opens it as a page.
    final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'application/octet-stream'));
    final url = web.URL.createObjectURL(blob);
    final link = web.HTMLAnchorElement()
      ..href = url
      ..download = name;
    web.document.body!.append(link);
    link.click();
    link.remove();
    // Some browsers read the link after click() returns: free the bytes a little later.
    Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
  }
}
