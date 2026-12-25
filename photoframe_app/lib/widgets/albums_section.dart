import 'dart:math';
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../services/frame_api.dart';
import 'glossy_surface.dart';
import 'photo_thumb.dart';

const List<int> kAlbumSlideIntervals = [3, 5, 10, 30, 60, 300];

String formatSlideIntervalLabel(int sec) {
  if (sec >= 60 && sec % 60 == 0) return '${sec ~/ 60}m';
  return '${sec}s';
}

class AlbumsSection extends StatelessWidget {
  final AppStrings s;
  final FrameApiService api;
  final AlbumsState albumsState;
  final List<PhotoItem> availablePhotos;
  final bool slideshowActive;
  final String frameActiveAlbumId;
  final bool ready;
  final bool busy;
  final ValueChanged<AlbumsState> onAlbumsChanged;
  final Future<void> Function(FrameAlbum album, bool play) onTogglePlayAlbum;
  final Future<void> Function() onPlayAllPhotos;
  final void Function(String message, {bool error}) onToast;

  const AlbumsSection({
    super.key,
    required this.s,
    required this.api,
    required this.albumsState,
    required this.availablePhotos,
    required this.slideshowActive,
    required this.frameActiveAlbumId,
    required this.ready,
    required this.busy,
    required this.onAlbumsChanged,
    required this.onTogglePlayAlbum,
    required this.onPlayAllPhotos,
    required this.onToast,
  });

  Map<String, PhotoItem> get _photoMap => {
        for (final p in availablePhotos) p.name: p,
      };

  String _generateAlbumId() {
    final rnd = Random();
    final ts = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final suffix = rnd.nextInt(36 * 36).toRadixString(36).padLeft(2, '0');
    return 'alb_${ts}_$suffix';
  }

  Future<String?> _showAlbumNameDialog(
    BuildContext context, {
    required String title,
    String initialValue = '',
    required String confirmLabel,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _AlbumNameDialog(
        title: title,
        hint: s.albumNameHint,
        initialValue: initialValue,
        cancelLabel: s.cancel,
        confirmLabel: confirmLabel,
      ),
    );
  }

  Future<void> _createAlbum(BuildContext context) async {
    if (albumsState.albums.length >= 12) {
      onToast(s.albumLimitToast, error: true);
      return;
    }
    final name = await _showAlbumNameDialog(
      context,
      title: s.createAlbumTitle,
      confirmLabel: s.saveBtn,
    );
    if (name == null || name.trim().isEmpty) return;
    final cleanName = name.trim();
    final newAlbum = FrameAlbum(
      id: _generateAlbumId(),
      name: cleanName.length > 32 ? cleanName.substring(0, 32) : cleanName,
      photos: const [],
      slideSec: 5,
      random: false,
    );
    onAlbumsChanged(
      AlbumsState(
        activeAlbumId: albumsState.activeAlbumId,
        albums: [...albumsState.albums, newAlbum],
      ),
    );
  }

  void _addPhotoToAlbum(FrameAlbum album, String photoName) {
    if (album.photos.contains(photoName)) {
      onToast(s.alreadyInAlbumToast(album.name));
      return;
    }
    if (album.photos.length >= 64) {
      onToast(s.albumPhotoLimitToast, error: true);
      return;
    }
    final updated = albumsState.albums.map((a) {
      if (a.id != album.id) return a;
      return a.copyWith(photos: [...a.photos, photoName]);
    }).toList();
    onAlbumsChanged(
      AlbumsState(
        activeAlbumId: albumsState.activeAlbumId,
        albums: updated,
      ),
    );
    onToast(s.addedToAlbumToast(album.name));
  }

  void _openAlbumSheet(BuildContext context, String albumId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111622),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AlbumDetailSheet(
        albumId: albumId,
        s: s,
        api: api,
        initialState: albumsState,
        availablePhotos: availablePhotos,
        slideshowActive: slideshowActive,
        frameActiveAlbumId: frameActiveAlbumId,
        ready: ready,
        busy: busy,
        onAlbumsChanged: onAlbumsChanged,
        onTogglePlayAlbum: onTogglePlayAlbum,
        onToast: onToast,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final map = _photoMap;
    final activeId =
        frameActiveAlbumId.isNotEmpty ? frameActiveAlbumId : albumsState.activeAlbumId;

    return GlossyCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      topColor: const Color(0xFF1A2234),
      bottomColor: const Color(0xFF0F141E),
      borderColor: const Color(0xFF00C2FF).withValues(alpha: 0.22),
      glowColor: const Color(0xFF00C2FF),
      glowAlpha: 0.08,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.folder_copy_rounded,
                size: 16,
                color: Color(0xFF00C2FF),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${s.albumsBoxTitle} (${albumsState.albums.length})',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              FilledButton.tonalIcon(
                key: const ValueKey('albums_new_btn'),
                onPressed: () => _createAlbum(context),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                ),
                icon: const Icon(Icons.create_new_folder_outlined, size: 16),
                label: Text(
                  s.newAlbumBtn,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF00C2FF).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFF00C2FF).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.link_rounded,
                      size: 13,
                      color: Color(0xFF7CE7FF),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      s.sharedLibraryBadge,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF7CE7FF),
                      ),
                    ),
                  ],
                ),
              ),
              if (activeId.isNotEmpty)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(
                    Icons.collections_rounded,
                    size: 14,
                    color: Color(0xFF7CE7FF),
                  ),
                  label: Text(
                    s.playAllPhotosBtn,
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: (!ready || busy) ? null : onPlayAllPhotos,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (albumsState.albums.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Text(
                s.albumEmptyHint,
                style: const TextStyle(fontSize: 11.5, color: Colors.white60),
              ),
            )
          else ...[
            SizedBox(
              height: 118,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: albumsState.albums.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (ctx, i) {
                  final album = albumsState.albums[i];
                  final existingPhotos = album.photos
                      .map((p) => map[p])
                      .whereType<PhotoItem>()
                      .toList();
                  final isPlaying = slideshowActive && activeId == album.id;
                  return _AlbumDropCard(
                    key: ValueKey('album_card_${album.id}'),
                    s: s,
                    api: api,
                    album: album,
                    cover: existingPhotos.isNotEmpty ? existingPhotos.first : null,
                    validCount: existingPhotos.length,
                    isPlaying: isPlaying,
                    canControl: ready && !busy,
                    onTap: () => _openAlbumSheet(context, album.id),
                    onDropPhoto: (photoName) => _addPhotoToAlbum(album, photoName),
                    onTogglePlay: () {
                      if (!isPlaying && existingPhotos.length < 2) {
                        onToast(s.albumNeedTwoPhotos, error: true);
                        return;
                      }
                      onTogglePlayAlbum(album, !isPlaying);
                    },
                  );
                },
              ),
            ),
            if (availablePhotos.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.drag_indicator_rounded,
                    size: 14,
                    color: Colors.white38,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      s.albumDragHint,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Colors.white54,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _AlbumDropCard extends StatelessWidget {
  final AppStrings s;
  final FrameApiService api;
  final FrameAlbum album;
  final PhotoItem? cover;
  final int validCount;
  final bool isPlaying;
  final bool canControl;
  final VoidCallback onTap;
  final ValueChanged<String> onDropPhoto;
  final VoidCallback onTogglePlay;

  const _AlbumDropCard({
    super.key,
    required this.s,
    required this.api,
    required this.album,
    required this.cover,
    required this.validCount,
    required this.isPlaying,
    required this.canControl,
    required this.onTap,
    required this.onDropPhoto,
    required this.onTogglePlay,
  });

  @override
  Widget build(BuildContext context) {
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data.isNotEmpty,
      onAcceptWithDetails: (details) => onDropPhoto(details.data),
      builder: (context, candidates, rejects) {
        final hovering = candidates.isNotEmpty;
        final accent = const Color(0xFF00C2FF);
        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 158,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: hovering
                    ? [
                        accent.withValues(alpha: 0.30),
                        accent.withValues(alpha: 0.14),
                      ]
                    : (isPlaying
                          ? [
                              accent.withValues(alpha: 0.22),
                              const Color(0xFF131A29),
                            ]
                          : const [Color(0xFF1E263A), Color(0xFF131825)]),
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: hovering
                    ? const Color(0xFF7CE7FF)
                    : (isPlaying
                          ? accent
                          : Colors.white.withValues(alpha: 0.12)),
                width: (hovering || isPlaying) ? 2.0 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.38),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
                if (hovering || isPlaying)
                  BoxShadow(
                    color: accent.withValues(alpha: hovering ? 0.50 : 0.30),
                    blurRadius: hovering ? 16 : 12,
                    offset: const Offset(0, 2),
                  ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: cover != null
                          ? PhotoThumb(
                              key: ValueKey('alb_cov_${cover!.name}:${cover!.size}'),
                              api: api,
                              name: cover!.name,
                              size: cover!.size,
                            )
                          : const Icon(
                              Icons.collections_outlined,
                              size: 20,
                              color: Colors.white38,
                            ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hovering ? s.dropHereLabel : album.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: hovering
                                  ? const Color(0xFF7CE7FF)
                                  : Colors.white,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.albumPhotoCount(validCount),
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isPlaying
                              ? s.playingAlbumTag
                              : '${formatSlideIntervalLabel(album.slideSec)} • ${album.random ? '⇄' : '→'}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isPlaying
                                ? const Color(0xFF7CE7FF)
                                : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      key: ValueKey('album_play_${album.id}'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: canControl ? onTogglePlay : null,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isPlaying
                              ? Colors.redAccent.withValues(alpha: 0.22)
                              : accent.withValues(
                                  alpha: canControl ? 0.2 : 0.08,
                                ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                          size: 16,
                          color: isPlaying
                              ? Colors.redAccent
                              : (canControl
                                    ? const Color(0xFF7CE7FF)
                                    : Colors.white30),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AlbumDetailSheet extends StatefulWidget {
  final String albumId;
  final AppStrings s;
  final FrameApiService api;
  final AlbumsState initialState;
  final List<PhotoItem> availablePhotos;
  final bool slideshowActive;
  final String frameActiveAlbumId;
  final bool ready;
  final bool busy;
  final ValueChanged<AlbumsState> onAlbumsChanged;
  final Future<void> Function(FrameAlbum album, bool play) onTogglePlayAlbum;
  final void Function(String message, {bool error}) onToast;

  const _AlbumDetailSheet({
    required this.albumId,
    required this.s,
    required this.api,
    required this.initialState,
    required this.availablePhotos,
    required this.slideshowActive,
    required this.frameActiveAlbumId,
    required this.ready,
    required this.busy,
    required this.onAlbumsChanged,
    required this.onTogglePlayAlbum,
    required this.onToast,
  });

  @override
  State<_AlbumDetailSheet> createState() => _AlbumDetailSheetState();
}

class _AlbumDetailSheetState extends State<_AlbumDetailSheet> {
  late AlbumsState _state;

  @override
  void initState() {
    super.initState();
    _state = widget.initialState;
  }

  FrameAlbum? get _album => _state.findById(widget.albumId);

  Map<String, PhotoItem> get _photoMap => {
        for (final p in widget.availablePhotos) p.name: p,
      };

  void _commit(AlbumsState next) {
    setState(() => _state = next);
    widget.onAlbumsChanged(next);
  }

  void _updateAlbum(FrameAlbum updated) {
    _commit(
      AlbumsState(
        activeAlbumId: _state.activeAlbumId,
        albums: _state.albums
            .map((a) => a.id == updated.id ? updated : a)
            .toList(),
      ),
    );
  }

  Future<void> _renameAlbum(FrameAlbum album) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _AlbumNameDialog(
        title: widget.s.renameAlbumTitle,
        hint: widget.s.albumNameHint,
        initialValue: album.name,
        cancelLabel: widget.s.cancel,
        confirmLabel: widget.s.renameBtn,
      ),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    final clean = name.trim();
    _updateAlbum(
      album.copyWith(name: clean.length > 32 ? clean.substring(0, 32) : clean),
    );
  }

  Future<void> _deleteAlbum(FrameAlbum album) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131721),
        title: Text(widget.s.deleteAlbumTitle(album.name)),
        content: Text(widget.s.deleteAlbumBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(widget.s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(widget.s.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final next = AlbumsState(
      activeAlbumId:
          _state.activeAlbumId == album.id ? '' : _state.activeAlbumId,
      albums: _state.albums.where((a) => a.id != album.id).toList(),
    );
    _commit(next);
    Navigator.pop(context);
  }

  Future<void> _pickPhotos(FrameAlbum album) async {
    final selected = await showDialog<List<String>>(
      context: context,
      builder: (_) => _QuickPickPhotosDialog(
        s: widget.s,
        api: widget.api,
        availablePhotos: widget.availablePhotos,
        initialSelected: album.photos,
      ),
    );
    if (selected == null || !mounted) return;
    _updateAlbum(album.copyWith(photos: selected.take(64).toList()));
  }

  void _movePhoto(FrameAlbum album, int from, int to) {
    if (to < 0 || to >= album.photos.length) return;
    final list = [...album.photos];
    final moved = list.removeAt(from);
    list.insert(to, moved);
    _updateAlbum(album.copyWith(photos: list));
  }

  void _removePhotoRef(FrameAlbum album, String photoName) {
    // Only removes reference from collection — NEVER deletes Flash file.
    _updateAlbum(
      album.copyWith(
        photos: album.photos.where((p) => p != photoName).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final album = _album;
    if (album == null) {
      return const SizedBox.shrink();
    }
    final map = _photoMap;
    final validCount = album.photos.where(map.containsKey).length;
    final activeId = widget.frameActiveAlbumId.isNotEmpty
        ? widget.frameActiveAlbumId
        : _state.activeAlbumId;
    final isPlaying = widget.slideshowActive && activeId == album.id;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          album.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${widget.s.albumPhotoCount(validCount)} • ${widget.s.sharedLibraryShort}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF7CE7FF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: widget.s.renameBtn,
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: () => _renameAlbum(album),
                  ),
                  IconButton(
                    tooltip: widget.s.delete,
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: Colors.redAccent,
                    ),
                    onPressed: () => _deleteAlbum(album),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Interval & Order controls
              Row(
                children: [
                  Text(
                    '${widget.s.albumIntervalLabel}:',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<int>(
                    value: kAlbumSlideIntervals.contains(album.slideSec)
                        ? album.slideSec
                        : 5,
                    dropdownColor: const Color(0xFF171D2C),
                    isDense: true,
                    items: kAlbumSlideIntervals
                        .map(
                          (sec) => DropdownMenuItem(
                            value: sec,
                            child: Text(formatSlideIntervalLabel(sec)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) _updateAlbum(album.copyWith(slideSec: v));
                    },
                  ),
                  const Spacer(),
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      album.random
                          ? widget.s.albumOrderShuffle
                          : widget.s.albumOrderSequential,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    avatar: Icon(
                      album.random
                          ? Icons.shuffle_rounded
                          : Icons.trending_flat_rounded,
                      size: 15,
                    ),
                    selected: album.random,
                    onSelected: (v) => _updateAlbum(album.copyWith(random: v)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: (!widget.ready || widget.busy)
                          ? null
                          : () async {
                              if (!isPlaying && validCount < 2) {
                                widget.onToast(
                                  widget.s.albumNeedTwoPhotos,
                                  error: true,
                                );
                                return;
                              }
                              Navigator.pop(context);
                              await widget.onTogglePlayAlbum(album, !isPlaying);
                            },
                      style: isPlaying
                          ? FilledButton.styleFrom(
                              backgroundColor: Colors.redAccent,
                            )
                          : null,
                      icon: Icon(
                        isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                      ),
                      label: Text(
                        isPlaying
                            ? widget.s.stopAlbumBtn
                            : widget.s.playAlbumBtn,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _pickPhotos(album),
                    icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                    label: Text(widget.s.addPhotosToAlbumBtn),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.s.albumRemoveRefNote,
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: album.photos.isEmpty
                    ? Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Text(
                          widget.s.albumEmptyPhotosHint,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white60,
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: album.photos.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (ctx, idx) {
                          final photoName = album.photos[idx];
                          final item = map[photoName];
                          final short = photoName.replaceFirst('/photo_', '');
                          return Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white10),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    color: Colors.black26,
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: item != null
                                      ? PhotoThumb(
                                          key: ValueKey(
                                            'sheet_${item.name}:${item.size}',
                                          ),
                                          api: widget.api,
                                          name: item.name,
                                          size: item.size,
                                        )
                                      : const Icon(
                                          Icons.hide_image_outlined,
                                          size: 18,
                                          color: Colors.white30,
                                        ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    short,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: widget.s.moveUpTip,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.arrow_upward, size: 17),
                                  onPressed: idx == 0
                                      ? null
                                      : () => _movePhoto(album, idx, idx - 1),
                                ),
                                IconButton(
                                  tooltip: widget.s.moveDownTip,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.arrow_downward, size: 17),
                                  onPressed: idx == album.photos.length - 1
                                      ? null
                                      : () => _movePhoto(album, idx, idx + 1),
                                ),
                                IconButton(
                                  tooltip: widget.s.removeFromAlbumTip,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.remove_circle_outline,
                                    size: 18,
                                    color: Colors.amberAccent,
                                  ),
                                  onPressed: () =>
                                      _removePhotoRef(album, photoName),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlbumNameDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String initialValue;
  final String cancelLabel;
  final String confirmLabel;

  const _AlbumNameDialog({
    required this.title,
    required this.hint,
    required this.initialValue,
    required this.cancelLabel,
    required this.confirmLabel,
  });

  @override
  State<_AlbumNameDialog> createState() => _AlbumNameDialogState();
}

class _AlbumNameDialogState extends State<_AlbumNameDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF131721),
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLength: 32,
        decoration: InputDecoration(
          hintText: widget.hint,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (val) => Navigator.pop(context, val),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _QuickPickPhotosDialog extends StatefulWidget {
  final AppStrings s;
  final FrameApiService api;
  final List<PhotoItem> availablePhotos;
  final List<String> initialSelected;

  const _QuickPickPhotosDialog({
    required this.s,
    required this.api,
    required this.availablePhotos,
    required this.initialSelected,
  });

  @override
  State<_QuickPickPhotosDialog> createState() => _QuickPickPhotosDialogState();
}

class _QuickPickPhotosDialogState extends State<_QuickPickPhotosDialog> {
  late final List<String> _ordered;

  @override
  void initState() {
    super.initState();
    _ordered = [...widget.initialSelected];
  }

  void _toggle(String name) {
    setState(() {
      if (_ordered.contains(name)) {
        _ordered.remove(name);
      } else if (_ordered.length < 64) {
        _ordered.add(name);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF131721),
      title: Text(widget.s.pickPhotosTitle),
      content: SizedBox(
        width: 320,
        height: 300,
        child: widget.availablePhotos.isEmpty
            ? Center(
                child: Text(
                  widget.s.emptyGalleryTitle,
                  style: const TextStyle(color: Colors.white60),
                ),
              )
            : GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                ),
                itemCount: widget.availablePhotos.length,
                itemBuilder: (ctx, idx) {
                  final item = widget.availablePhotos[idx];
                  final picked = _ordered.contains(item.name);
                  return GestureDetector(
                    onTap: () => _toggle(item.name),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: picked
                              ? const Color(0xFF00C2FF)
                              : Colors.white12,
                          width: picked ? 2.5 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PhotoThumb(
                            key: ValueKey('pick_${item.name}:${item.size}'),
                            api: widget.api,
                            name: item.name,
                            size: item.size,
                          ),
                          if (picked)
                            Container(
                              color: const Color(0xFF00C2FF)
                                  .withValues(alpha: 0.25),
                              alignment: Alignment.topRight,
                              padding: const EdgeInsets.all(4),
                              child: const Icon(
                                Icons.check_circle,
                                size: 18,
                                color: Color(0xFF7CE7FF),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.s.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ordered),
          child: Text(widget.s.doneBtn),
        ),
      ],
    );
  }
}
