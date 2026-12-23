import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import 'track_cover.dart';

void showSongActionsSheet(BuildContext context, WidgetRef ref, Song song) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF13161D),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      final lib = ref.read(libraryProvider);
      final isFav = lib.favorites.any((s) => s.videoId == song.videoId);
      final player = ref.read(playerProvider);

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                leading: TrackCover(url: song.bestThumbnail, size: 48, radius: 8),
                title: Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
                subtitle: Text(
                  song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                ),
              ),
              const Divider(color: Color(0xFF232834), height: 12),
              ListTile(
                leading: const Icon(Icons.playlist_play_rounded),
                title: const Text('Putar berikutnya'),
                onTap: () {
                  Navigator.pop(ctx);
                  player.playNextInQueue(song);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Akan diputar berikutnya')),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: const Text('Tambah ke antrean'),
                onTap: () {
                  Navigator.pop(ctx);
                  player.addToQueue(song);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Ditambahkan ke antrean')),
                  );
                },
              ),
              ListTile(
                leading: Icon(
                  isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: isFav ? const Color(0xFFFB7185) : null,
                ),
                title: Text(isFav ? 'Hapus dari Favorit' : 'Simpan ke Favorit'),
                onTap: () {
                  Navigator.pop(ctx);
                  ref.read(libraryProvider.notifier).toggleFavorite(song);
                },
              ),
              ListTile(
                leading: const Icon(Icons.library_add_rounded),
                title: const Text('Simpan ke Playlist'),
                onTap: () {
                  Navigator.pop(ctx);
                  showAddToPlaylistDialog(context, ref, song);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

void showAddToPlaylistDialog(BuildContext context, WidgetRef ref, Song song) {
  final playlists = ref.read(libraryProvider).playlists;
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF13161D),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          const Text(
            'Pilih Playlist',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFF1F2636),
              child: Icon(Icons.add_rounded, color: Colors.white),
            ),
            title: const Text('Buat playlist baru'),
            onTap: () async {
              Navigator.pop(ctx);
              final ctrl = TextEditingController();
              final name = await showDialog<String>(
                context: context,
                builder: (dCtx) => AlertDialog(
                  backgroundColor: const Color(0xFF151821),
                  title: const Text('Playlist Baru'),
                  content: TextField(
                    controller: ctrl,
                    autofocus: true,
                    decoration: const InputDecoration(hintText: 'Nama playlist...'),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx),
                      child: const Text('Batal'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dCtx, ctrl.text.trim()),
                      child: const Text('Buat'),
                    ),
                  ],
                ),
              );
              ctrl.dispose();
              if (name != null && name.isNotEmpty) {
                await ref.read(libraryProvider.notifier).createPlaylist(name);
                final newest = ref.read(libraryProvider).playlists.first;
                await ref.read(libraryProvider.notifier).addSongToPlaylist(newest.id, song);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Disimpan ke "$name"')),
                  );
                }
              }
            },
          ),
          ...playlists.map((pl) => ListTile(
                leading: TrackCover(url: pl.bestCover, size: 42, radius: 8),
                title: Text(pl.name),
                subtitle: Text(
                  '${pl.songs.length} lagu',
                  style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ref.read(libraryProvider.notifier).addSongToPlaylist(pl.id, song);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Ditambahkan ke "${pl.name}"')),
                    );
                  }
                },
              )),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}
