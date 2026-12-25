import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import '../models/eq_preset.dart';
import '../models/song.dart';
import '../services/innertube_service.dart';
import '../services/storage_service.dart';
import '../services/ytmusic_service.dart';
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
  Future<void>? _initFuture;
  bool _disposed = false;
  bool _busy = false;
  bool _playing = false;
  bool _shuffle = false;
  bool _autoRadio = true;
  bool _loadingRadio = false;
  WhyRepeatMode _repeatMode = WhyRepeatMode.off;

  int _loadToken = 0;
  int _completedHandledToken = -1;
  int _retriedErrorToken = -1;

  List<Song> _queue = [];
  int _currentIndex = -1;

  List<double> _eqBands = EqPreset.flat();
  double _preamp = 0.0;
  bool _eqEnabled = true;

  StreamSubscription<MpvPlaybackState>? _stateSub;
  StreamSubscription<PlayerError>? _errSub;
  StreamSubscription<MediaSessionCommand>? _mediaCmdSub;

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

  Future<void> init() {
    if (_initialized || _disposed) return Future<void>.value();
    return _initFuture ??= _doInit();
  }

  Future<void> _doInit() async {
    _listenPlayback();
    try {
      await _player
          .setMediaSession(
            const MediaSession(autoApplyPlaylistNavigation: false),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
    try {
      await _restoreEq().timeout(const Duration(seconds: 4));
    } catch (_) {}
    try {
      _autoRadio = await _storage.loadAutoRadio();
    } catch (_) {}
    _initialized = true;
  }

  void _listenPlayback() {
    _stateSub = _player.stream.playbackState.listen((state) {
      if (_disposed) return;
      if (state == MpvPlaybackState.playing) {
        _setPlaying(true);
        _setBusy(false);
      } else if (state == MpvPlaybackState.paused) {
        _setPlaying(false);
      } else if (state == MpvPlaybackState.completed) {
        _setPlaying(false);
        if (!_busy && _completedHandledToken != _loadToken) {
          _completedHandledToken = _loadToken;
          unawaited(_handleTrackCompleted());
        }
      }
    });

    _mediaCmdSub = _player.stream.mediaSessionCommands.listen((cmd) {
      if (_disposed) return;
      switch (cmd) {
        case MediaSessionCommandNext():
          unawaited(playNext());
        case MediaSessionCommandPrevious():
          unawaited(playPrev());
        case _:
          break;
      }
    });

    _errSub = _player.stream.error.listen((e) {
      if (_disposed) return;
      final cur = currentSong;
      if (cur != null) {
        _yt.invalidate(cur.videoId);
        if (!_busy && _retriedErrorToken != _loadToken && _currentIndex >= 0) {
          _retriedErrorToken = _loadToken;
          unawaited(_loadAndPlayIndex(_currentIndex, forceRefresh: true));
          return;
        }
      }
      _emitError(e.message);
    });
  }

  Future<void> _loadAndPlayIndex(
    int index, {
    bool forceRefresh = false,
  }) async {
    if (_disposed || index < 0 || index >= _queue.length) return;
    final token = ++_loadToken;
    _completedHandledToken = -1;
    if (!forceRefresh) {
      _retriedErrorToken = -1;
    }

    _currentIndex = index;
    final song = _queue[index];
    _setBusy(true);
    _safeAdd(_nowPlaying, song);
    unawaited(_ref.read(libraryProvider.notifier).recordHistory(song));
    await _updateMediaSession(song);

    try {
      AudioStreamSource source;
      try {
        try {
          source = await _yt.getAudioSource(song.videoId, refresh: forceRefresh);
        } catch (_) {
          if (forceRefresh) rethrow;
          source = await _yt.getAudioSource(song.videoId, refresh: true);
        }
      } catch (ytErr) {
        final cookie = _ref.read(libraryProvider).ytCookie;
        final fallbackUrl = await _innertube.getDirectAudioUrl(
          song.videoId,
          cookie: cookie.isNotEmpty ? cookie : null,
        );
        if (fallbackUrl != null) {
          source = AudioStreamSource(url: fallbackUrl);
        } else {
          throw ytErr;
        }
      }

      if (token != _loadToken || _disposed) return;

      final uri = YTMusicService.parseValidHttpUri(source.url);
      if (uri == null) {
        throw const FormatException('URL stream audio tidak valid');
      }

      final safeHeaders = YTMusicService.sanitizeHeaders(source.headers);
      await _player.open(
        Media(
          uri.toString(),
          httpHeaders: safeHeaders.isEmpty ? null : safeHeaders,
          extras: {
            'videoId': song.videoId,
            'title': song.title,
            'artist': song.artist,
          },
        ),
        play: true,
      );

      if (token != _loadToken || _disposed) return;
      unawaited(_prefetchNext());
    } catch (e) {
      if (token == _loadToken && !_disposed) {
        _setPlaying(false);
        _emitError('Gagal memuat audio: $e');
      }
    } finally {
      if (token == _loadToken && !_disposed) {
        _setBusy(false);
      }
    }
  }

  Future<void> _prefetchNext() async {
    final nextIdx = _currentIndex + 1;
    if (nextIdx < 0 || nextIdx >= _queue.length || _disposed) return;
    final nextSong = _queue[nextIdx];
    try {
      await _yt.getAudioSource(nextSong.videoId);
    } catch (_) {}
  }

  Future<void> _handleTrackCompleted() async {
    if (_disposed || _queue.isEmpty || _currentIndex < 0) return;

    if (_repeatMode == WhyRepeatMode.one) {
      _completedHandledToken = -1;
      try {
        await _player.seek(Duration.zero);
        await _player.play();
        _setPlaying(true);
      } catch (_) {
        await _loadAndPlayIndex(_currentIndex);
      }
      return;
    }

    if (_currentIndex + 1 < _queue.length) {
      await _loadAndPlayIndex(_currentIndex + 1);
      return;
    }

    if (_repeatMode == WhyRepeatMode.all) {
      await _loadAndPlayIndex(0);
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
          final fallback =
              await _yt.searchSongs('${seed.artist} audio', limit: 10);
          nextTracks =
              fallback.where((s) => s.videoId != seed.videoId).toList();
        }
        final existing = _queue.map((e) => e.videoId).toSet();
        final fresh =
            nextTracks.where((s) => !existing.contains(s.videoId)).toList();
        if (fresh.isNotEmpty && !_disposed) {
          final startAt = _queue.length;
          _queue = [..._queue, ...fresh];
          _safeAdd(_queueCtrl, List.unmodifiable(_queue));
          await _loadAndPlayIndex(startAt);
          return;
        }
      } catch (_) {
      } finally {
        _loadingRadio = false;
      }
    }

    _setPlaying(false);
  }

  Future<void> _updateMediaSession(Song song) async {
    if (_disposed) return;
    try {
      final artUri = YTMusicService.parseValidHttpUri(song.bestThumbnail);
      await _player
          .setMediaSession(
            MediaSession(
              title: song.title,
              artist: song.artist,
              duration: song.duration,
              autoApplyPlaylistNavigation: false,
              artwork: artUri != null
                  ? MediaSessionArtwork.uri(artUri)
                  : MediaSessionArtwork.none,
            ),
          )
          .timeout(const Duration(seconds: 4));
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
      _emitError('EQ: $e');
    }
  }

  Future<void> _applyPreamp() async {
    try {
      await _player.setVolumeGain(_preamp.clamp(-12.0, 12.0).toDouble());
    } catch (e) {
      _emitError('Preamp: $e');
    }
  }

  void _safeAdd<T>(StreamController<T> ctrl, T value) {
    if (!_disposed && !ctrl.isClosed) {
      ctrl.add(value);
    }
  }

  void _emitError(String message) => _safeAdd(_errorCtrl, message);

  void _setPlaying(bool v) {
    if (_playing == v) return;
    _playing = v;
    _safeAdd(_playingCtrl, v);
  }

  void _setBusy(bool v) {
    if (_busy == v) return;
    _busy = v;
    _safeAdd(_busyCtrl, v);
  }

  Future<void> openQueue(List<Song> songs, {int startIndex = 0}) async {
    if (songs.isEmpty || _disposed) return;
    _queue = List.of(songs);
    final idx = startIndex.clamp(0, _queue.length - 1);
    _currentIndex = idx;
    _setPlaying(false);
    _setBusy(true);
    _safeAdd(_queueCtrl, List.unmodifiable(_queue));
    _safeAdd(_nowPlaying, _queue[idx]);
    final token = ++_loadToken;
    await init();
    if (token != _loadToken || _disposed) return;
    await _loadAndPlayIndex(idx);
  }

  Future<void> playNextInQueue(Song song) async {
    if (_queue.isEmpty) {
      await openQueue([song], startIndex: 0);
      return;
    }
    final insertAt = (_currentIndex + 1).clamp(0, _queue.length);
    _queue.insert(insertAt, song);
    _safeAdd(_queueCtrl, List.unmodifiable(_queue));
  }

  Future<void> addToQueue(Song song) async {
    if (_queue.isEmpty) {
      await openQueue([song], startIndex: 0);
      return;
    }
    _queue.add(song);
    _safeAdd(_queueCtrl, List.unmodifiable(_queue));
  }

  Future<void> toggleShuffle() async {
    _shuffle = !_shuffle;
    if (_shuffle && _queue.length > 2 && _currentIndex >= 0) {
      final cur = _queue[_currentIndex];
      final rest = _queue.where((s) => s.videoId != cur.videoId).toList()
        ..shuffle();
      _queue = [cur, ...rest];
      _currentIndex = 0;
      _safeAdd(_queueCtrl, List.unmodifiable(_queue));
    }
    _safeAdd(_modeCtrl, null);
  }

  void cycleRepeatMode() {
    _repeatMode = switch (_repeatMode) {
      WhyRepeatMode.off => WhyRepeatMode.all,
      WhyRepeatMode.all => WhyRepeatMode.one,
      WhyRepeatMode.one => WhyRepeatMode.off,
    };
    _safeAdd(_modeCtrl, null);
  }

  Future<void> toggleAutoRadio() async {
    _autoRadio = !_autoRadio;
    await _storage.saveAutoRadio(_autoRadio);
    _safeAdd(_modeCtrl, null);
  }

  Future<void> jumpTo(int index) async {
    if (index < 0 || index >= _queue.length || _disposed) return;
    _currentIndex = index;
    _setPlaying(false);
    _setBusy(true);
    _safeAdd(_nowPlaying, _queue[index]);
    final token = ++_loadToken;
    await init();
    if (token != _loadToken || _disposed) return;
    await _loadAndPlayIndex(index);
  }

  Future<void> playNext() async {
    if (_queue.isEmpty || _disposed) return;
    if (_currentIndex + 1 < _queue.length) {
      await jumpTo(_currentIndex + 1);
    } else if (_repeatMode == WhyRepeatMode.all) {
      await jumpTo(0);
    } else if (_autoRadio) {
      await _handleTrackCompleted();
    }
  }

  Future<void> playPrev() async {
    if (_queue.isEmpty || _disposed) return;
    if (position.inSeconds > 4) {
      await seek(Duration.zero);
      return;
    }
    final prev = _currentIndex > 0 ? _currentIndex - 1 : _queue.length - 1;
    await jumpTo(prev);
  }

  Future<void> togglePlay() async {
    if (_disposed || _queue.isEmpty || currentSong == null) return;
    try {
      if (_playing) {
        await _player.pause();
        _setPlaying(false);
      } else {
        final pbState = _player.state.playbackState;
        if (pbState == MpvPlaybackState.completed) {
          _completedHandledToken = -1;
          await _player.seek(Duration.zero);
          await _player.play();
          _setPlaying(true);
        } else if (pbState == MpvPlaybackState.idle) {
          await _loadAndPlayIndex(_currentIndex);
        } else {
          await _player.play();
          _setPlaying(true);
        }
      }
    } catch (e) {
      _emitError('$e');
    }
  }

  Future<void> seek(Duration pos) async {
    try {
      await _player.seek(pos);
    } catch (e) {
      _emitError('$e');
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
    _disposed = true;
    await _stateSub?.cancel();
    await _errSub?.cancel();
    await _mediaCmdSub?.cancel();
    await _nowPlaying.close();
    await _playingCtrl.close();
    await _busyCtrl.close();
    await _queueCtrl.close();
    await _modeCtrl.close();
    await _errorCtrl.close();
    await _player.dispose();
  }
}
