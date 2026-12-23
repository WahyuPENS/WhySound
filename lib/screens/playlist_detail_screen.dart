import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/playlist_model.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/track_cover.dart';
import '../widgets/song_actions_sheet.dart';
import 'player_screen.dart';

class PlaylistDetailScreen extends ConsumerStatefulWidget {
  final UserPlaylist playlist;
  const PlaylistDetailScreen({super.key, required this.playlist});

  @override
  ConsumerState<PlaylistDetailScreen> createState() =>
      _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  List<Song>? _remoteSongs;
  bool _loadingRemote = false;

  @override
  void initState() {
    super.initState();
    if (widget.playlist.isRemote) {
      _loadRemote();
    }
  }

  Future<void> _loadRemote() async {
    setState(() => _loadingRemote = true);
    final songs = await ref
        .read(libraryProvider.notifier)
        .loadRemotePlaylistSongs(widget.playlist.id);
    if (mounted) {
      setState(() {
        _remoteSongs = songs;
        _loadingRemote = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final currentPl = widget.playlist.isRemote
        ? widget.playlist
        : lib.playlists.firstWhere(
            (p) => p.id == widget.playlist.id,
            orElse: () => widget.playlist,
          );
    final songs = widget.playlist.isRemote ? (_remoteSongs ?? const []) : currentPl.songs;
    final player = ref.read(playerProvider);

    return Scaffold(
      body: AmbientBackdrop(
        imageUrl: currentPl.bestCover.isNotEmpty
            ? currentPl.bestCover
            : (songs.isNotEmpty ? songs.first.bestThumbnail : null),
        intensity: 0.38,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              backgroundColor: Colors.transparent,
              title: Text(currentPl.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              actions: [
                if (!currentPl.isRemote)
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () async {
                      await ref
                          .read(libraryProvider.notifier)
                          .deletePlaylist(currentPl.id);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
              ],
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  children: [
                    TrackCover(
                      url: currentPl.bestCover.isNotEmpty
                          ? currentPl.bestCover
                          : (songs.isNotEmpty ? songs.first.bestThumbnail : ''),
                      size: 168,
                      radius: 16,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      currentPl.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${songs.length} lagu${currentPl.isRemote ? ' · YouTube Music' : ''}',
                      style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    if (songs.isNotEmpty)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFF3F4F6),
                              foregroundColor: const Color(0xFF090B0F),
                              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const PlayerScreen()),
                              );
                              player.openQueue(songs, startIndex: 0);
                            },
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Putar Semua', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white24),
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                            ),
                            onPressed: () {
                              final shuffled = List<Song>.of(songs)..shuffle();
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const PlayerScreen()),
                              );
                              player.openQueue(shuffled, startIndex: 0);
                            },
                            icon: const Icon(Icons.shuffle_rounded, size: 18),
                            label: const Text('Acak'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (_loadingRemote)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (songs.isEmpty)
              const SliverFillRemaining(
                child: Center(
                  child: Text('Playlist masih kosong', style: TextStyle(color: Color(0xFF9CA3AF))),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, i) {
                    final s = songs[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      leading: TrackCover(url: s.bestThumbnail, size: 48, radius: 8),
                      title: Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
                      ),
                      subtitle: Text(
                        s.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                      ),
                      trailing: currentPl.isRemote
                          ? IconButton(
                              icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF9CA3AF)),
                              onPressed: () => showSongActionsSheet(context, ref, s),
                            )
                          : IconButton(
                              icon: const Icon(Icons.remove_circle_outline_rounded,
                                  color: Color(0xFF9CA3AF), size: 20),
                              onPressed: () => ref
                                  .read(libraryProvider.notifier)
                                  .removeSongFromPlaylist(currentPl.id, s.videoId),
                            ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const PlayerScreen()),
                        );
                        player.openQueue(songs, startIndex: i);
                      },
                    );
                  },
                  childCount: songs.length,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
