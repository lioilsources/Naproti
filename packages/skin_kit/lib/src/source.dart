import 'dart:io';

import 'package:flutter/services.dart';

/// Where the files of one unpacked world pack come from.
abstract class PackSource {
  /// Bytes of [path] inside the pack, or null when the file does not exist.
  Future<Uint8List?> bytes(String path);
}

/// A pack bundled with the app (Farma is part of the base app, NAPROTI_PLAN 9.1).
class AssetPackSource implements PackSource {
  AssetPackSource(this.root, {AssetBundle? bundle}) : bundle = bundle ?? rootBundle;

  final String root;
  final AssetBundle bundle;

  @override
  Future<Uint8List?> bytes(String path) async {
    try {
      final data = await bundle.load('$root/$path');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } on Object {
      // the asset is not in the bundle
      return null;
    }
  }
}

/// A pack unpacked on disk (downloaded packs, M6).
class FilePackSource implements PackSource {
  FilePackSource(this.dir);

  final Directory dir;

  @override
  Future<Uint8List?> bytes(String path) async {
    final f = File('${dir.path}/$path');
    return await f.exists() ? f.readAsBytes() : null;
  }
}

/// A pack held in memory (tests).
class MemoryPackSource implements PackSource {
  MemoryPackSource(this.files);

  final Map<String, Uint8List> files;

  @override
  Future<Uint8List?> bytes(String path) async => files[path];
}
