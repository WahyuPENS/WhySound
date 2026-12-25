import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/playlist_model.dart';
import '../models/song.dart';

class AudioStreamSource {
  final String url;
  final Map<String, String> headers;

  const AudioStreamSource({
    required this.url,
    this.headers = const {},
  });
}

class YTMusicService {
  final YoutubeExplode _yt = YoutubeExplode();
  final Map<String, ({AudioStreamSource source, DateTime expiresAt})> _urlCache =
      {};
  static const _cacheTtl = Duration(minutes: 90);

  static final _forbiddenHeaderKey = RegExp(r'[\r\n,:\x00]');
  static final _forbiddenHeaderVal = RegExp(r'[\r\n,\x00]');

  /// Validates that [rawUrl] is an absolute HTTP(S) URL with a non-empty host.
  static Uri? parseValidHttpUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if ((scheme != 'http' && scheme != 'https') || uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  /// Strips header entries forbidden by `mpv_audio_kit` (no `,`, `\r`, `\n`, `\x00`
  /// in values, and no `,`, `:`, `\r`, `\n`, `\x00` in keys).
  static Map<String, String> sanitizeHeaders(Map<String, String> raw) {
    final safe = <String, String>{};
    raw.forEach((key, value) {
      final k = key.trim();
      final v = value.trim();
      if (k.isEmpty || v.isEmpty) return;
      if (_forbiddenHeaderKey.hasMatch(k)) return;
      if (_forbiddenHeaderVal.hasMatch(v)) return;
      safe[k] = v;
    });
    return safe;
  }

  Future<List<Song>> searchSongs(String query, {int limit = 20}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    try {
      // TypeFilters.video avoids youtube_explode_dart 3.1.0's FormatException
      // when search results contain "Streamed X ago" metadata.
      final results = await _yt.search
          .searchContent(trimmed, filter: TypeFilters.video)
          .timeout(const Duration(seconds: 15));
      final songs = results
          .whereType<SearchVideo>()
          .take(limit)
          .map(_searchVideoToSong)
          .toList();
      if (songs.isNotEmpty) return songs;
    } catch (_) {
      // Fall through to standard search below.
    }

    final fallback = await _yt.search
        .search(trimmed)
        .timeout(const Duration(seconds: 15));
    return fallback
        .take(limit)
        .map((v) => Song(
              videoId: v.id.value,
              title: v.title,
              artist: v.author,
              thumbnail: v.thumbnails.highResUrl.isNotEmpty
                  ? v.thumbnails.highResUrl
                  : v.thumbnails.mediumResUrl,
              duration: v.duration,
            ))
        .toList();
  }

  Song _searchVideoToSong(SearchVideo v) {
    final thumb = v.thumbnails.isNotEmpty ? v.thumbnails.last.url.toString() : null;
    return Song(
      videoId: v.id.value,
      title: v.title,
      artist: v.author,
      thumbnail: thumb,
      duration: _parseDurationText(v.duration),
    );
  }

  Duration? _parseDurationText(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return null;
    final parts = clean.split(':').map((p) => int.tryParse(p.trim())).toList();
    if (parts.any((p) => p == null)) return null;
    if (parts.length == 2) {
      return Duration(minutes: parts[0]!, seconds: parts[1]!);
    }
    if (parts.length == 3) {
      return Duration(hours: parts[0]!, minutes: parts[1]!, seconds: parts[2]!);
    }
    return null;
  }

  Future<UserPlaylist> importYoutubePlaylist(String urlOrId) async {
    final pl = await _yt.playlists.get(urlOrId.trim());
    final songs = <Song>[];
    await for (final v in _yt.playlists.getVideos(pl.id)) {
      songs.add(Song(
        videoId: v.id.value,
        title: v.title,
        artist: v.author,
        thumbnail: v.thumbnails.highResUrl.isNotEmpty
            ? v.thumbnails.highResUrl
            : v.thumbnails.mediumResUrl,
        duration: v.duration,
      ));
      if (songs.length >= 100) break;
    }
    return UserPlaylist(
      id: 'yt_${pl.id.value}_${DateTime.now().millisecondsSinceEpoch}',
      name: pl.title.isNotEmpty ? pl.title : 'Playlist YouTube',
      songs: songs,
      coverUrl: songs.isNotEmpty ? songs.first.bestThumbnail : null,
    );
  }

  /// Resolves a direct playable HTTPS audio stream URL using empirically verified
  /// YouTube API clients, without relying on `resolve://` or JS challenge solvers.
  Future<AudioStreamSource> getAudioSource(
    String videoId, {
    bool refresh = false,
  }) async {
    final id = videoId.trim();
    if (id.isEmpty) {
      throw ArgumentError('Video ID tidak boleh kosong');
    }

    final cached = _urlCache[id];
    if (!refresh &&
        cached != null &&
        DateTime.now().isBefore(cached.expiresAt)) {
      return cached.source;
    }

    // Verified client order from live probe: androidSdkless -> androidVr -> ios -> default -> tv.
    // Note: iOS UA contains a comma ("iPhone16,2"), which mpv_audio_kit rejects in Media.httpHeaders,
    // and direct URLs returned HTTP 206 without custom User-Agent headers.
    final attempts = <(String, List<YoutubeApiClient>?)>[
      ('androidSdkless', [YoutubeApiClient.androidSdkless]),
      ('androidVr', [YoutubeApiClient.androidVr]),
      ('ios', [YoutubeApiClient.ios]),
      ('default', null),
      ('tv', [YoutubeApiClient.tv]),
    ];

    Object? lastError;
    for (final (label, clients) in attempts) {
      try {
        final manifest = await _yt.videos.streams
            .getManifest(id, ytClients: clients)
            .timeout(const Duration(seconds: 18));
        final picked = _pickBestStream(manifest);
        if (picked != null) {
          final uri = parseValidHttpUri(picked.url.toString());
          if (uri != null) {
            final source = AudioStreamSource(
              url: uri.toString(),
              headers: sanitizeHeaders(const {}),
            );
            _urlCache[id] = (
              source: source,
              expiresAt: DateTime.now().add(_cacheTtl),
            );
            return source;
          }
        }
        lastError = Exception('Tidak ada URL stream valid dari client $label');
      } catch (e) {
        lastError = e;
      }
    }

    throw Exception(
      'Stream audio tidak tersedia untuk video ini ($id): ${lastError ?? "gagal ekstraksi"}',
    );
  }

  Future<String> getAudioUrl(String videoId, {bool refresh = false}) async {
    final source = await getAudioSource(videoId, refresh: refresh);
    return source.url;
  }

  StreamInfo? _pickBestStream(StreamManifest manifest) {
    final hlsSet = manifest.hls.toSet();

    List<StreamInfo> sortedValid(Iterable<StreamInfo> items) {
      final list = items
          .where((s) => parseValidHttpUri(s.url.toString()) != null)
          .toList()
        ..sort(
          (a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
        );
      return list;
    }

    // 1. Direct non-HLS audio-only stream (highest bitrate).
    final directAudio = sortedValid(
      manifest.audioOnly.where((s) => !hlsSet.contains(s)),
    );
    if (directAudio.isNotEmpty) return directAudio.first;

    // 2. Any audio-only stream (including HLS).
    final anyAudio = sortedValid(manifest.audioOnly);
    if (anyAudio.isNotEmpty) return anyAudio.first;

    // 3. Direct non-HLS muxed stream.
    final directMuxed = sortedValid(
      manifest.muxed.where((s) => !hlsSet.contains(s)),
    );
    if (directMuxed.isNotEmpty) return directMuxed.first;

    // 4. Final fallback: HLS streams.
    final anyHls = sortedValid(manifest.hls);
    if (anyHls.isNotEmpty) return anyHls.first;

    return null;
  }

  void invalidate(String videoId) => _urlCache.remove(videoId.trim());
  void clearCache() => _urlCache.clear();
  void dispose() => _yt.close();
}
