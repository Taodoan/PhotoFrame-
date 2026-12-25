import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/frame_api.dart';

/// Shared zero-flicker photo thumbnail backed by RAM -> Disk -> dedup -> HTTP queue.
class PhotoThumb extends StatefulWidget {
  final FrameApiService api;
  final String name;
  final int size;
  final BoxFit fit;

  const PhotoThumb({
    super.key,
    required this.api,
    required this.name,
    required this.size,
    this.fit = BoxFit.cover,
  });

  @override
  State<PhotoThumb> createState() => _PhotoThumbState();
}

class _PhotoThumbState extends State<PhotoThumb> {
  late Future<Uint8List> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.api.fetchPhotoThumb(widget.name, widget.size);
  }

  @override
  void didUpdateWidget(covariant PhotoThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name || oldWidget.size != widget.size) {
      _future = widget.api.fetchPhotoThumb(widget.name, widget.size);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _future,
      builder: (ctx, snap) {
        if (snap.hasData) {
          return Image.memory(
            snap.data!,
            fit: widget.fit,
            gaplessPlayback: true,
          );
        }
        if (snap.hasError) {
          return const Center(
            child: Icon(Icons.broken_image, size: 20, color: Colors.white30),
          );
        }
        return const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    );
  }
}
