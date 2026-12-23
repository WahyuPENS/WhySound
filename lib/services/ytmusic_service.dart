import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/song.dart';
import '../models/playlist_model.dart';

class YTMusicService {
  final YoutubeExplode _yt = YoutubeExplode();
  final Map<String, ({String url, DateTime expiresAt})> _urlCache = {};
  static const _cacheTtl = Duration(hours: 2);

  Future<List<Song>> searchSongs(String query, {int limit = 20}) async {
    final results = await _yt.search.search(query);
    return results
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

  Future<String> getAudioUrl(String videoId, {bool refresh = false}) async {
    final cached = _urlCache[videoId];
    if (!refresh &&
        cached != null &&
        DateTime.now().isBefore(cached.expiresAt)) {
      return cached.url;
    }

    final manifest = await _yt.videos.streams.getManifest(
      videoId,
      ytClients: [YoutubeApiClient.androidVr, YoutubeApiClient.safari],
    );

    final String url;
    if (manifest.audioOnly.isNotEmpty) {
      url = manifest.audioOnly.withHighestBitrate().url.toString();
    } else if (manifest.muxed.isNotEmpty) {
      url = manifest.muxed.withHighestBitrate().url.toString();
    } else {
      throw Exception('Stream audio tidak tersedia untuk lagu ini');
    }

    _urlCache[videoId] = (url: url, expiresAt: DateTime.now().add(_cacheTtl));
    return url;
  }

  void invalidate(String videoId) => _urlCache.remove(videoId);
  void clearCache() => _urlCache.clear();
  void dispose() => _yt.close();
}
