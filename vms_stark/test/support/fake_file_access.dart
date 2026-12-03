import 'dart:typed_data';

import 'package:vms_stark/data/file_access.dart';

/// [FileAccess] without a browser: [pick] returns [next] (null = the user cancelled); [save] records the call.
class FakeFileAccess implements FileAccess {
  PickedFile? next;
  final saved = <(String, Uint8List)>[];

  @override
  Future<PickedFile?> pick() async => next;

  @override
  void save(String name, Uint8List bytes) => saved.add((name, bytes));
}
