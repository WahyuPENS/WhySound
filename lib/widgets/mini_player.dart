import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/song.dart';
import '../providers/player_provider.dart';
import '../screens/player_screen.dart';
import 'track_cover.dart';

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    return StreamBuilder<bool>(
      stream: player.busyStream,
      initialData: player.busy,
      builder: (context, busySnap) {
        final busy = busySnap.data ?? false;
        return StreamBuilder<bool>(
          stream: player.playingStream,
          initialData: player.isPlaying,
          builder: (context, playingSnap) {
            final playing = playingSnap.data ?? false;
            return StreamBuilder<Song?>(
              stream: player.nowPlayingStream,
              initialData: player.currentSong,
              builder: (context, songSnap) {
                final song = songSnap.data ?? player.currentSong;
                if (song == null) return const SizedBox.shrink();

                return Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Material(
                      color: const Color(0xFF181C26),
                      child: InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const PlayerScreen()),
                        ),
                        child: SizedBox(
                          height: 64,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Opacity(
                                opacity: 0.28,
                                child: ImageFiltered(
                                  imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                                  child: CachedNetworkImage(
                                    imageUrl: song.bestThumbnail,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => const SizedBox.shrink(),
                                  ),
                                ),
                              ),
                              Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF11141C).withValues(alpha: 0.62),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                child: Row(
                                  children: [
                                    TrackCover(
                                      url: song.bestThumbnail,
                                      size: 44,
                                      radius: 10,
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            song.title,
                                            style: const TextStyle(
                                              color: Color(0xFFF3F4F6),
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13.5,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            song.artist,
                                            style: const TextStyle(
                                              color: Color(0xFF9CA3AF),
                                              fontSize: 11.5,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    busy
                                        ? const SizedBox(
                                            width: 36,
                                            height: 36,
                                            child: Padding(
                                              padding: EdgeInsets.all(8),
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            ),
                                          )
                                        : IconButton(
                                            icon: Icon(
                                              playing
                                                  ? Icons.pause_rounded
                                                  : Icons.play_arrow_rounded,
                                              color: Colors.white,
                                              size: 28,
                                            ),
                                            onPressed: () => player.togglePlay(),
                                          ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.skip_next_rounded,
                                        color: Colors.white70,
                                        size: 26,
                                      ),
                                      onPressed: busy ? null : () => player.playNext(),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 10,
                                right: 10,
                                bottom: 0,
                                child: StreamBuilder<Duration>(
                                  stream: player.positionStream,
                                  initialData: player.position,
                                  builder: (_, posSnap) {
                                    final pos = posSnap.data ?? Duration.zero;
                                    final dur = player.duration > Duration.zero
                                        ? player.duration
                                        : (song.duration ?? Duration.zero);
                                    final ratio = dur.inMilliseconds > 0
                                        ? (pos.inMilliseconds / dur.inMilliseconds)
                                            .clamp(0.0, 1.0)
                                        : 0.0;
                                    return ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: busy ? null : ratio,
                                        minHeight: 2.5,
                                        backgroundColor: Colors.white12,
                                        color: const Color(0xFF7DD3FC),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
