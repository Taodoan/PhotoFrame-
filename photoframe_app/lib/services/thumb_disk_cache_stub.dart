import 'dart:typed_data';

class ThumbDiskCache {
  ThumbDiskCache({Object? directory, this.maxEntries = 120});

  final int maxEntries;

  Future<Uint8List?> read(String host, String name, int size) async => null;

  Future<void> write(String host, String name, int size, Uint8List bytes) async {}

  Future<void> deleteForPhoto(String host, String name) async {}

  static String sanitizeKey(String host, String name, int size) {
    final raw = '${host}_${name}_$size';
    return raw.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  }
}
