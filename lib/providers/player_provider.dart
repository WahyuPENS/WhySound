import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import '../models/song.dart';
import '../models/eq_preset.dart';
import '../services/ytmusic_service.dart';
import '../services/storage_service.dart';
import '../services/innertube_service.dart';
import 'library_provider.dart';

enum WhyRepeatMode { off, all, one }

final playerProvider = Provider<WhyPlayer>((ref) {
  final player = WhyPlayer(ref);
  ref.onDispose(() => player.dispose());
  return player;
});

class WhyPlayer {
  final Ref _ref;
  final Player _player = Player();
  late final YTMusicService _yt = _ref.read(ytServiceProvider);
  late final StorageService _storage = _ref.read(storageProvider);
  late final InnerTubeService _innertube = _ref.read(innertubeProvider);

  bool _initialized = false;
  bool _busy = false;
  bool _playing = false;
  bool _shuffle = false;
  bool _autoRadio = true;
  bool _manualSkip = false;
  bool _loadingRadio = false;
  WhyRepeatMode _repeatMode = WhyRepeatMode.off;

  List<Song> _queue = [];
  int _currentIndex = -1;

  List<double> _eqBands = EqPreset.flat();
  double _preamp = 0.0;
  bool _eqEnabled = true;

  StreamSubscription<MpvPlaybackState>? _stateSub;
  StreamSubscription<Playlist>? _playlistSub;
  StreamSubscription<PlayerError>? _errSub;

  final _nowPlaying = StreamController<Song?>.broadcast();
  final _playingCtrl = StreamController<bool>.broadcast();
  final _busyCtrl = StreamController<bool>.broadcast();
  final _queueCtrl = StreamController<List<Song>>.broadcast();
  final _modeCtrl = StreamController<void>.broadcast();
  final _errorCtrl = StreamController<String>.broadcast();

  WhyPlayer(this._ref);

  Stream<Song?> get nowPlayingStream => _nowPlaying.stream;
  Stream<bool> get playingStream => _playingCtrl.stream;
  Stream<bool> get busyStream => _busyCtrl.stream;
  Stream<List<Song>> get queueStream => _queueCtrl.stream;
  Stream<void> get modeStream => _modeCtrl.stream;
  Stream<String> get errorStream => _errorCtrl.stream;
  Stream<Duration> get positionStream => _player.stream.position;

  Song? get currentSong =>
      _currentIndex >= 0 && _currentIndex < _queue.length
          ? _queue[_currentIndex]
          : null;

  List<Song> get queue => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;
  bool get isPlaying => _playing;
  bool get busy => _busy;
  bool get isShuffle => _shuffle;
  bool get autoRadio => _autoRadio;
  WhyRepeatMode get repeatMode => _repeatMode;
  Duration get position => _player.state.playback.position;
  Duration get duration => _player.state.playback.duration;
  List<double> get eqBands => List.unmodifiable(_eqBands);
  double get preamp => _preamp;
  bool get eqEnabled => _eqEnabled;

  Future<void> init() async {
    if (_initialized) return;
    _listenPlayback();
    await _registerResolver();
    await _player.setMediaSession(const MediaSession());
    await _restoreEq();
    _autoRadio = await _storage.loadAutoRadio();
    _initialized = true;
  }

  Future<void> _registerResolver() async {
    await _player.setSourceResolver((request) async {
      final id = request.media.extras?['videoId'] as String?;
      if (id == null) return null;
      _setBusy(true);
      try {
        try {
          return await _yt.getAudioUrl(id);
        } catch (_) {
          return await _yt.getAudioUrl(id, refresh: true);
        }
      } catch (e) {
        _errorCtrl.add('Gagal memuat audio: $e');
        rethrow;
      } finally {
        _setBusy(false);
      }
    });
  }

  void _listenPlayback() {
    _stateSub = _player.stream.playbackState.listen((state) {
      if (state == MpvPlaybackState.playing) {
        _setPlaying(true);
      } else if (state == MpvPlaybackState.paused) {
        _setPlaying(false);
      } else if (state == MpvPlaybackState.completed) {
        _handleTrackCompleted();
      }
    });

    _playlistSub = _player.stream.playlist.listen((playlist) {
      final idx = playlist.index;
      if (idx < 0 || idx >= _queue.length || idx == _currentIndex) return;

      if (_repeatMode == WhyRepeatMode.one && !_manualSkip && _currentIndex >= 0) {
        _player.jump(_currentIndex);
        _player.play();
        return;
      }
      _manualSkip = false;
      _currentIndex = idx;
      final song = _queue[idx];
      _nowPlaying.add(song);
      _updateMediaSession(song);
      _ref.read(libraryProvider.notifier).recordHistory(song);
    });

    _errSub = _player.stream.error.listen((e) {
      final cur = currentSong;
      if (cur != null) _yt.invalidate(cur.videoId);
      _errorCtrl.add(e.message);
    });
  }

  Future<void> _handleTrackCompleted() async {
    if (_repeatMode == WhyRepeatMode.one && _currentIndex >= 0) {
      await _player.seek(Duration.zero);
      await _player.play();
      return;
    }

    if (_currentIndex >= _queue.length - 1) {
      if (_repeatMode == WhyRepeatMode.all && _queue.isNotEmpty) {
        await jumpTo(0);
        return;
      }
      if (_autoRadio && currentSong != null && !_loadingRadio) {
        _loadingRadio = true;
        try {
          final seed = currentSong!;
          final cookie = _ref.read(libraryProvider).ytCookie;
          var nextTracks = await _innertube.getRadioQueue(
            seed.videoId,
            cookie: cookie.isNotEmpty ? cookie : null,
          );
          if (nextTracks.isEmpty) {
            final fallback = await _yt.searchSongs('${seed.artist} audio', limit: 10);
            nextTracks = fallback.where((s) => s.videoId != seed.videoId).toList();
          }
          final existing = _queue.map((e) => e.videoId).toSet();
          final fresh = nextTracks.where((s) => !existing.contains(s.videoId)).toList();
          if (fresh.isNotEmpty) {
            final startAt = _queue.length;
            final merged = [..._queue, ...fresh];
            await openQueue(merged, startIndex: startAt);
            return;
          }
        } catch (_) {
        } finally {
          _loadingRadio = false;
        }
      }
      _setPlaying(false);
    }
  }

  Future<void> _updateMediaSession(Song song) async {
    try {
      final artUri = Uri.tryParse(song.bestThumbnail);
      await _player.setMediaSession(
        artUri != null
            ? MediaSession(
                title: song.title,
                artist: song.artist,
                artwork: MediaSessionArtwork.uri(artUri),
              )
            : MediaSession(
                title: song.title,
                artist: song.artist,
              ),
      );
    } catch (_) {}
  }

  Future<void> _restoreEq() async {
    final saved = await _storage.loadEq();
    _eqBands = saved.bands;
    _preamp = saved.preamp;
    _eqEnabled = saved.enabled;
    await _applyEq();
    await _applyPreamp();
  }

  Future<void> _applyEq() async {
    try {
      if (!_eqEnabled) {
        await _player.setAudioEffects(const []);
        return;
      }
      final params = <String, double>{};
      for (var i = 0; i < _eqBands.length; i++) {
        final mult = math.pow(10, _eqBands[i] / 20).toDouble();
        params['${i + 1}b'] = mult.clamp(0.0, 20.0).toDouble();
      }
      await _player.setAudioEffects([
        SuperequalizerEffect(params: params),
      ]);
    } catch (e) {
      _errorCtrl.add('EQ: $e');
    }
  }

  Future<void> _applyPreamp() async {
    try {
      await _player.setVolumeGain(_preamp.clamp(-12.0, 12.0).toDouble());
    } catch (e) {
      _errorCtrl.add('Preamp: $e');
    }
  }

  void _setPlaying(bool v) {
    if (_playing == v) return;
    _playing = v;
    _playingCtrl.add(v);
  }

  void _setBusy(bool v) {
    if (_busy == v) return;
    _busy = v;
    _busyCtrl.add(v);
  }

  Future<void> openQueue(List<Song> songs, {int startIndex = 0}) async {
    if (songs.isEmpty) return;
    _setBusy(true);
    try {
      await init();
      _manualSkip = true;
      _queue = List.of(songs);
      _currentIndex = startIndex.clamp(0, _queue.length - 1);
      _queueCtrl.add(_queue);

      final song = _queue[_currentIndex];
      _nowPlaying.add(song);
      await _updateMediaSession(song);
      _ref.read(libraryProvider.notifier).recordHistory(song);

      final medias = _queue
          .map((s) => Media(
                'resolve://${s.videoId}',
                extras: {'videoId': s.videoId},
              ))
          .toList();

      await _player.openAll(medias, index: _currentIndex, play: true);
    } catch (e) {
      _setPlaying(false);
      _errorCtrl.add('Gagal memutar: $e');
      rethrow;
    } finally {
      _manualSkip = false;
      _setBusy(false);
    }
  }

  Future<void> playNextInQueue(Song song) async {
    if (_queue.isEmpty) {
      await openQueue([song], startIndex: 0);
      return;
    }
    final insertAt = (_currentIndex + 1).clamp(0, _queue.length);
    _queue.insert(insertAt, song);
    _queueCtrl.add(_queue);
  }

  Future<void> addToQueue(Song song) async {
    if (_queue.isEmpty) {
      await openQueue([song], startIndex: 0);
      return;
    }
    _queue.add(song);
    _queueCtrl.add(_queue);
  }

  Future<void> toggleShuffle() async {
    _shuffle = !_shuffle;
    if (_shuffle && _queue.length > 2 && _currentIndex >= 0) {
      final cur = _queue[_currentIndex];
      final rest = _queue.where((s) => s.videoId != cur.videoId).toList()..shuffle();
      _queue = [cur, ...rest];
      _currentIndex = 0;
      _queueCtrl.add(_queue);
    }
    _modeCtrl.add(null);
  }

  void cycleRepeatMode() {
    _repeatMode = switch (_repeatMode) {
      WhyRepeatMode.off => WhyRepeatMode.all,
      WhyRepeatMode.all => WhyRepeatMode.one,
      WhyRepeatMode.one => WhyRepeatMode.off,
    };
    _modeCtrl.add(null);
  }

  Future<void> toggleAutoRadio() async {
    _autoRadio = !_autoRadio;
    await _storage.saveAutoRadio(_autoRadio);
    _modeCtrl.add(null);
  }

  Future<void> jumpTo(int index) async {
    if (index < 0 || index >= _queue.length) return;
    try {
      await init();
      _manualSkip = true;
      await openQueue(_queue, startIndex: index);
    } catch (e) {
      _errorCtrl.add('Gagal berpindah lagu: $e');
    } finally {
      _manualSkip = false;
    }
  }

  Future<void> playNext() async {
    if (_queue.isEmpty) return;
    _manualSkip = true;
    try {
      if (_currentIndex + 1 < _queue.length) {
        await jumpTo(_currentIndex + 1);
      } else if (_repeatMode == WhyRepeatMode.all) {
        await jumpTo(0);
      } else if (_autoRadio) {
        await _handleTrackCompleted();
      }
    } finally {
      _manualSkip = false;
    }
  }

  Future<void> playPrev() async {
    if (_queue.isEmpty) return;
    if (position.inSeconds > 4) {
      await seek(Duration.zero);
      return;
    }
    _manualSkip = true;
    try {
      final prev = _currentIndex > 0 ? _currentIndex - 1 : _queue.length - 1;
      await jumpTo(prev);
    } finally {
      _manualSkip = false;
    }
  }

  Future<void> togglePlay() async {
    try {
      if (_playing) {
        await _player.pause();
        _setPlaying(false);
      } else {
        await _player.play();
        _setPlaying(true);
      }
    } catch (e) {
      _errorCtrl.add('$e');
    }
  }

  Future<void> seek(Duration pos) async {
    try {
      await _player.seek(pos);
    } catch (e) {
      _errorCtrl.add('$e');
    }
  }

  Future<void> setEqBand(int index, double value) async {
    if (index < 0 || index >= _eqBands.length) return;
    _eqBands[index] = value;
    await _applyEq();
  }

  Future<void> setPreamp(double value) async {
    _preamp = value;
    await _applyPreamp();
  }

  Future<void> setEqEnabled(bool enabled) async {
    _eqEnabled = enabled;
    await _applyEq();
  }

  Future<void> applyPreset(EqPreset preset) async {
    _eqBands = List.of(preset.gains);
    _preamp = preset.preamp;
    await _applyEq();
    await _applyPreamp();
  }

  Future<void> saveEqToPrefs() async {
    await _storage.saveEq(
      bands: _eqBands,
      preamp: _preamp,
      enabled: _eqEnabled,
    );
  }

  Future<void> dispose() async {
    await _stateSub?.cancel();
    await _playlistSub?.cancel();
    await _errSub?.cancel();
    await _nowPlaying.close();
    await _playingCtrl.close();
    await _busyCtrl.close();
    await _queueCtrl.close();
    await _modeCtrl.close();
    await _errorCtrl.close();
    await _player.dispose();
  }
}
