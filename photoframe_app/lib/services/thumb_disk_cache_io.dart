import 'dart:io';
import 'dart:typed_data';

class ThumbDiskCache {
  final Directory? _overrideDir;
  final int maxEntries;

  ThumbDiskCache({Object? directory, this.maxEntries = 120})
      : _overrideDir = directory is Directory ? directory : null;

  Directory? _resolveDir({bool create = false}) {
    try {
      final dir = _overrideDir ??
          Directory('${Directory.systemTemp.path}${Platform.pathSeparator}pf_thumbs');
      if (create && !dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  static String sanitizeSegment(String value) {
    return value.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  }

  static String sanitizeKey(String host, String name, int size) {
    return sanitizeSegment('${host}_${name}_$size');
  }

  static String _photoPrefix(String host, String name) {
    return '${sanitizeSegment('${host}_$name')}_';
  }

  Future<Uint8List?> read(String host, String name, int size) async {
    try {
      final dir = _resolveDir();
      if (dir == null || !dir.existsSync()) return null;
      final file = File(
        '${dir.path}${Platform.pathSeparator}${sanitizeKey(host, name, size)}.bin',
      );
      if (!file.existsSync()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;
      // Touch mtime best-effort so active thumbs survive pruning.
      try {
        await file.setLastModified(DateTime.now());
      } catch (_) {}
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(
    String host,
    String name,
    int size,
    Uint8List bytes,
  ) async {
    if (bytes.isEmpty) return;
    try {
      final dir = _resolveDir(create: true);
      if (dir == null) return;
      final target = File(
        '${dir.path}${Platform.pathSeparator}${sanitizeKey(host, name, size)}.bin',
      );
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      if (target.existsSync()) {
        await target.delete();
      }
      await tmp.rename(target.path);
      await _pruneIfNeeded(dir);
    } catch (_) {
      // Gracefully ignore IO errors on restricted/mock environments.
    }
  }

  Future<void> deleteForPhoto(String host, String name) async {
    try {
      final dir = _resolveDir();
      if (dir == null || !dir.existsSync()) return;
      final prefix = _photoPrefix(host, name);
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final base = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last
            : entity.path;
        if (base.startsWith(prefix)) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  Future<void> _pruneIfNeeded(Directory dir) async {
    try {
      final files = <MapEntry<File, DateTime>>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.bin')) continue;
        try {
          final stat = await entity.stat();
          files.add(MapEntry(entity, stat.modified));
        } catch (_) {}
      }
      if (files.length <= maxEntries) return;
      files.sort((a, b) => b.value.compareTo(a.value));
      for (final entry in files.skip(maxEntries)) {
        try {
          await entry.key.delete();
        } catch (_) {}
      }
    } catch (_) {}
  }
}
