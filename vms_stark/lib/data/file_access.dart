import 'dart:typed_data';

/// A file the user chose.
class PickedFile {
  const PickedFile(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// Choosing and saving files. The browser version is in browser_file_access.dart (main.dart only), so widget tests
/// run without a browser.
abstract interface class FileAccess {
  /// Null when the user closes the picker without choosing.
  Future<PickedFile?> pick();

  /// Hands the bytes to the browser as a download named [name].
  void save(String name, Uint8List bytes);
}
