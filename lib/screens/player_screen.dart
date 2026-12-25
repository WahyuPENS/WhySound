import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../services/lyrics_service.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/track_cover.dart';
import '../widgets/song_actions_sheet.dart';
import 'equalizer_screen.dart';

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  final _lyricsService = LyricsService();
  Song? _song;
  bool _playing = false;
  bool _busy = false;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  double? _draggingMs;
  bool _showLyrics = false;
  bool _loadingLyrics = false;
  LyricsResult? _lyrics;
  final _lyricsScrollCtrl = ScrollController();
  List<GlobalKey> _lyricKeys = [];
  int _lastAutoScrolledIdx = -1;
  DateTime? _userScrollPauseUntil;

  StreamSubscription<bool>? _playSub;
  StreamSubscription<bool>? _busySub;
  StreamSubscription<Song?>? _songSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<void>? _modeSub;
  StreamSubscription<String>? _errSub;
  String? _lastError;
  late final WhyPlayer _player;

  @override
  void initState() {
    super.initState();
    _player = ref.read(playerProvider);
    _song = _player.currentSong;
    _playing = _player.isPlaying;
    _busy = _player.busy;
    _pos = _player.position;
    _dur = _player.duration > Duration.zero
        ? _player.duration
        : (_song?.duration ?? Duration.zero);

    _songSub = _player.nowPlayingStream.listen((s) {
      if (!mounted) return;
      setState(() {
        _song = s;
        _pos = Duration.zero;
        _dur = s?.duration ?? Duration.zero;
        _draggingMs = null;
        _lastError = null;
        _lyrics = null;
        _lyricKeys = [];
        _lastAutoScrolledIdx = -1;
      });
      if (_showLyrics && s != null) _loadLyrics(s);
    });
    _playSub = _player.playingStream.listen((p) {
      if (mounted) setState(() => _playing = p);
    });
    _busySub = _player.busyStream.listen((b) {
      if (mounted) setState(() => _busy = b);
    });
    _modeSub = _player.modeStream.listen((_) {
      if (mounted) setState(() {});
    });
    _errSub = _player.errorStream.listen((msg) {
      if (!mounted || msg.trim().isEmpty) return;
      setState(() => _lastError = msg);
    });
    _posSub = _player.positionStream.listen((p) {
      if (!mounted) return;
      final d = _player.duration;
      setState(() {
        _pos = p;
        if (d > Duration.zero) _dur = d;
      });
    });
  }

  Future<void> _loadLyrics(Song song) async {
    setState(() => _loadingLyrics = true);
    final res = await _lyricsService.fetchLyrics(song);
    if (mounted && _song?.videoId == song.videoId) {
      setState(() {
        _lyrics = res;
        _lyricKeys = List.generate(res.synced.length, (_) => GlobalKey());
        _lastAutoScrolledIdx = -1;
        _loadingLyrics = false;
      });
    }
  }

  @override
  void dispose() {
    _lyricsScrollCtrl.dispose();
    _playSub?.cancel();
    _busySub?.cancel();
    _songSub?.cancel();
    _posSub?.cancel();
    _modeSub?.cancel();
    _errSub?.cancel();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  void _openQueueSheet() {
    final queue = _player.queue;
    if (queue.isEmpty) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF13161D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final activeIdx = _player.currentIndex;
        return SafeArea(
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Antrean (${queue.length})',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    FilterChip(
                      label: const Text('Auto-Radio', style: TextStyle(fontSize: 11.5)),
                      selected: _player.autoRadio,
                      onSelected: (_) async {
                        await _player.toggleAutoRadio();
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: queue.length,
                  itemBuilder: (_, i) {
                    final item = queue[i];
                    final isCurrent = i == activeIdx;
                    return ListTile(
                      leading: TrackCover(url: item.bestThumbnail, size: 42, radius: 8),
                      title: Text(
                        item.title,
                        style: TextStyle(
                          color: isCurrent
                              ? const Color(0xFF7DD3FC)
                              : const Color(0xFFF3F4F6),
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                          fontSize: 13.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        item.artist,
                        style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: isCurrent
                          ? const Icon(Icons.graphic_eq_rounded,
                              color: Color(0xFF7DD3FC), size: 20)
                          : null,
                      onTap: () {
                        Navigator.pop(ctx);
                        _player.jumpTo(i);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLyricsView() {
    if (_loadingLyrics) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF7DD3FC)),
      );
    }
    final res = _lyrics;
    if (res == null || res.isEmpty) {
      return const Center(
        child: Text(
          'Lirik tidak ditemukan untuk lagu ini',
          style: TextStyle(color: Color(0xFF9CA3AF)),
        ),
      );
    }
    if (res.hasSynced) {
      int activeIdx = -1;
      for (var i = 0; i < res.synced.length; i++) {
        if (_pos >= res.synced[i].time) activeIdx = i;
      }
      if (_lyricKeys.length != res.synced.length) {
        _lyricKeys = List.generate(res.synced.length, (_) => GlobalKey());
      }
      final pauseUntil = _userScrollPauseUntil;
      final canAutoScroll = pauseUntil == null || DateTime.now().isAfter(pauseUntil);
      if (activeIdx >= 0 &&
          activeIdx < _lyricKeys.length &&
          activeIdx != _lastAutoScrolledIdx &&
          canAutoScroll) {
        _lastAutoScrolledIdx = activeIdx;
        final key = _lyricKeys[activeIdx];
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final ctx = key.currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(
              ctx,
              alignment: 0.42,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
            );
          }
        });
      }
      return NotificationListener<UserScrollNotification>(
        onNotification: (_) {
          _userScrollPauseUntil = DateTime.now().add(const Duration(seconds: 4));
          return false;
        },
        child: SingleChildScrollView(
          controller: _lyricsScrollCtrl,
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 8),
          child: Column(
            children: [
              for (var i = 0; i < res.synced.length; i++)
                GestureDetector(
                  key: _lyricKeys[i],
                  onTap: () {
                    _userScrollPauseUntil = null;
                    _player.seek(res.synced[i].time);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      style: TextStyle(
                        fontSize: i == activeIdx ? 20 : 16,
                        fontWeight: i == activeIdx ? FontWeight.bold : FontWeight.w500,
                        color: i == activeIdx ? Colors.white : Colors.white38,
                        height: 1.35,
                      ),
                      child: Text(res.synced[i].text, textAlign: TextAlign.center),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Text(
        res.plain,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 16, color: Colors.white70, height: 1.65),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final isFav = _song != null && lib.favorites.any((f) => f.videoId == _song!.videoId);
    final maxMs = _dur.inMilliseconds > 0 ? _dur.inMilliseconds.toDouble() : 1.0;
    final currentMs = (_draggingMs ?? _pos.inMilliseconds.toDouble())
        .clamp(0.0, maxMs)
        .toDouble();

    return Scaffold(
      body: AmbientBackdrop(
        imageUrl: _song?.bestThumbnail,
        intensity: 0.52,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
            child: Column(
              children: [
                // TOP BAR
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _modePill('Lagu', !_showLyrics, () {
                                setState(() => _showLyrics = false);
                              }),
                              _modePill('Lirik', _showLyrics, () {
                                setState(() => _showLyrics = true);
                                if (_lyrics == null && _song != null) {
                                  _loadLyrics(_song!);
                                }
                              }),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.more_vert_rounded),
                      onPressed: _song == null
                          ? null
                          : () => showSongActionsSheet(context, ref, _song!),
                    ),
                  ],
                ),

                // CENTER AREA: ARTWORK OR LYRICS
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: _showLyrics
                        ? _buildLyricsView()
                        : Center(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(22),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    blurRadius: 34,
                                    offset: const Offset(0, 18),
                                  ),
                                ],
                              ),
                              child: TrackCover(
                                url: _song?.bestThumbnail ?? '',
                                size: 280,
                                radius: 22,
                              ),
                            ),
                          ),
                  ),
                ),

                // TITLE, ARTIST & FAVORITE
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _song?.title ?? 'Tidak ada lagu',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _song?.artist ?? '-',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.white70,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (_song != null)
                      IconButton(
                        iconSize: 26,
                        icon: Icon(
                          isFav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: isFav ? const Color(0xFFFB7185) : Colors.white70,
                        ),
                        onPressed: () => ref
                            .read(libraryProvider.notifier)
                            .toggleFavorite(_song!),
                      ),
                  ],
                ),
                if (_lastError != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFB7185).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFFFB7185).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline_rounded,
                            color: Color(0xFFFB7185), size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _lastError!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFFECDD3),
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        if (_song != null)
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () {
                              setState(() => _lastError = null);
                              _player.jumpTo(_player.currentIndex);
                            },
                            child: const Text(
                              'Coba lagi',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // SEEKBAR
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3.5,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  ),
                  child: Slider(
                    value: currentMs,
                    max: maxMs,
                    onChanged: _dur.inMilliseconds > 0
                        ? (v) => setState(() => _draggingMs = v)
                        : null,
                    onChangeEnd: (v) async {
                      await _player.seek(Duration(milliseconds: v.round()));
                      if (mounted) setState(() => _draggingMs = null);
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _fmt(Duration(milliseconds: currentMs.round())),
                        style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                      ),
                      Text(
                        _fmt(_dur),
                        style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // PLAYBACK CONTROLS
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.shuffle_rounded,
                        color: _player.isShuffle
                            ? const Color(0xFF7DD3FC)
                            : Colors.white54,
                      ),
                      onPressed: () => _player.toggleShuffle(),
                    ),
                    IconButton(
                      iconSize: 38,
                      icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
                      onPressed: _busy ? null : () => _player.playPrev(),
                    ),
                    Container(
                      width: 68,
                      height: 68,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: _busy
                            ? const SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.6,
                                  color: Color(0xFF090B0F),
                                ),
                              )
                            : IconButton(
                                iconSize: 38,
                                icon: Icon(
                                  _playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: const Color(0xFF090B0F),
                                ),
                                onPressed: () => _player.togglePlay(),
                              ),
                      ),
                    ),
                    IconButton(
                      iconSize: 38,
                      icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                      onPressed: _busy ? null : () => _player.playNext(),
                    ),
                    IconButton(
                      icon: Icon(
                        _player.repeatMode == WhyRepeatMode.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        color: _player.repeatMode != WhyRepeatMode.off
                            ? const Color(0xFF7DD3FC)
                            : Colors.white54,
                      ),
                      onPressed: () => _player.cycleRepeatMode(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // BOTTOM UTILITY ROW
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    TextButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const EqualizerScreen()),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 18, color: Colors.white70),
                      label: const Text('Equalizer', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                    ),
                    TextButton.icon(
                      onPressed: _openQueueSheet,
                      icon: const Icon(Icons.queue_music_rounded, size: 18, color: Colors.white70),
                      label: const Text('Antrean', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _modePill(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: active ? Colors.white.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            color: active ? Colors.white : Colors.white60,
          ),
        ),
      ),
    );
  }
}
