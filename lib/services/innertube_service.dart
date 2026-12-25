import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import '../models/song.dart';
import '../models/playlist_model.dart';

typedef JsonMap = Map<String, dynamic>;

class InnerTubeService {
  static const _origin = 'https://music.youtube.com';
  static const _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static String? extractSapisid(String rawCookie) {
    for (final part in rawCookie.split(';')) {
      final idx = part.indexOf('=');
      if (idx <= 0) continue;
      final k = part.substring(0, idx).trim();
      final v = part.substring(idx + 1).trim();
      if (k == 'SAPISID' || k == '__Secure-3PAPISID') {
        if (v.isNotEmpty) return v;
      }
    }
    return null;
  }

  Map<String, String> _headers(String? cookie) {
    final hdrs = <String, String>{
      'Content-Type': 'application/json',
      'User-Agent': _ua,
      'Origin': _origin,
      'Referer': '$_origin/',
      'X-Origin': _origin,
      'X-Goog-AuthUser': '0',
      'Accept-Language': 'id-ID,id;q=0.9,en-US;q=0.8',
    };
    if (cookie != null && cookie.isNotEmpty) {
      hdrs['Cookie'] = cookie;
      final sapisid = extractSapisid(cookie);
      if (sapisid != null) {
        final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final hash =
            sha1.convert(utf8.encode('$ts $sapisid $_origin')).toString();
        hdrs['Authorization'] = 'SAPISIDHASH ${ts}_$hash';
      }
    }
    return hdrs;
  }

  Map<String, dynamic> _context() => {
        'client': {
          'clientName': 'WEB_REMIX',
          'clientVersion': '1.20250101.01.00',
          'hl': 'id',
          'gl': 'ID',
        },
      };

  Future<JsonMap?> _post(
    String endpoint,
    Map<String, dynamic> body, {
    String? cookie,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_origin/youtubei/v1/$endpoint?prettyPrint=false'),
            headers: _headers(cookie),
            body: jsonEncode({'context': _context(), ...body}),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Auto-Radio / Up Next (jalan dengan maupun tanpa login)
  Future<List<Song>> getRadioQueue(String videoId, {String? cookie}) async {
    final data = await _post(
      'next',
      {
        'videoId': videoId,
        'playlistId': 'RDAMVM$videoId',
        'isAudioOnly': true,
      },
      cookie: cookie,
    );
    if (data == null) return [];
    final found = <Song>[];
    final seen = <String>{videoId};
    _collectSongs(data, found, seen, limit: 15);
    return found;
  }

  /// Browse YT Music: FEmusic_home, FEmusic_history, VLLM (Liked), atau browseId playlist
  Future<List<Song>> browseTracks(String browseId, {String? cookie, int limit = 40}) async {
    final data = await _post('browse', {'browseId': browseId}, cookie: cookie);
    if (data == null) return [];
    final found = <Song>[];
    final seen = <String>{};
    _collectSongs(data, found, seen, limit: limit);
    return found;
  }

  /// Daftar Playlist milik akun YT Music
  Future<List<UserPlaylist>> browseAccountPlaylists(String cookie) async {
    final data = await _post(
      'browse',
      {'browseId': 'FEmusic_liked_playlists'},
      cookie: cookie,
    );
    if (data == null) return [];
    final playlists = <UserPlaylist>[];
    final seenIds = <String>{};
    _collectPlaylists(data, playlists, seenIds);
    return playlists;
  }

  static bool _isValidHttpUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
  }

  /// Picks the highest-bitrate playable audio stream URL from an InnerTube
  /// `/youtubei/v1/player` JSON payload, preferring `adaptiveFormats` audio-only
  /// entries and falling back to `formats` when needed.
  static String? extractBestAudioUrl(Map<String, dynamic> playerJson) {
    final streaming = playerJson['streamingData'];
    if (streaming is! Map) return null;

    String? pickFrom(dynamic list, {required bool audioOnly}) {
      if (list is! List) return null;
      final candidates = <({String url, int bitrate})>[];
      for (final item in list) {
        if (item is! Map) continue;
        final rawUrl = item['url']?.toString().trim() ?? '';
        if (rawUrl.isEmpty || !_isValidHttpUrl(rawUrl)) continue;
        final mime = (item['mimeType']?.toString() ?? '').toLowerCase();
        if (audioOnly && !mime.startsWith('audio/')) continue;
        final bitrate = (item['bitrate'] as num?)?.toInt() ?? 0;
        candidates.add((url: rawUrl, bitrate: bitrate));
      }
      if (candidates.isEmpty) return null;
      candidates.sort((a, b) => b.bitrate.compareTo(a.bitrate));
      return candidates.first.url;
    }

    return pickFrom(streaming['adaptiveFormats'], audioOnly: true) ??
        pickFrom(streaming['formats'], audioOnly: false);
  }

  /// Independent fallback calling YouTube's InnerTube `/player` API directly so
  /// audio-only URLs still resolve even if video-only streams return HTTP 403.
  Future<String?> getDirectAudioUrl(String videoId, {String? cookie}) async {
    final id = videoId.trim();
    if (id.isEmpty) return null;

    final clients = <Map<String, dynamic>>[
      {
        'clientName': 'ANDROID',
        'clientVersion': '20.10.38',
        'osName': 'Android',
        'osVersion': '11',
        'hl': 'en',
        'gl': 'US',
      },
      {
        'clientName': 'IOS',
        'clientVersion': '20.10.4',
        'deviceMake': 'Apple',
        'deviceModel': 'iPhone16,2',
        'osName': 'iOS',
        'osVersion': '18.1.0.22B83',
        'hl': 'en',
        'gl': 'US',
      },
    ];

    for (final client in clients) {
      try {
        final hdrs = <String, String>{
          'Content-Type': 'application/json',
        };
        if (cookie != null && cookie.isNotEmpty) {
          hdrs['Cookie'] = cookie;
          final sapisid = extractSapisid(cookie);
          if (sapisid != null) {
            final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
            final hash = sha1
                .convert(utf8.encode('$ts $sapisid https://www.youtube.com'))
                .toString();
            hdrs['Authorization'] = 'SAPISIDHASH ${ts}_$hash';
            hdrs['Origin'] = 'https://www.youtube.com';
          }
        }
        final res = await http
            .post(
              Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
              headers: hdrs,
              body: jsonEncode({
                'videoId': id,
                'context': {'client': client},
              }),
            )
            .timeout(const Duration(seconds: 12));
        if (res.statusCode != 200) continue;
        final decoded = jsonDecode(res.body);
        if (decoded is! Map<String, dynamic>) continue;
        final status =
            (decoded['playabilityStatus'] as Map?)?['status']?.toString();
        if (status != 'OK') continue;
        final url = extractBestAudioUrl(decoded);
        if (url != null) return url;
      } catch (_) {
        // Try next client.
      }
    }
    return null;
  }

  void _collectSongs(
    dynamic node,
    List<Song> out,
    Set<String> seen, {
    required int limit,
  }) {
    if (out.length >= limit || node == null) return;
    if (node is List) {
      for (final item in node) {
        _collectSongs(item, out, seen, limit: limit);
        if (out.length >= limit) return;
      }
      return;
    }
    if (node is! Map) return;

    if (node.containsKey('musicResponsiveListItemRenderer')) {
      final s = _parseResponsiveTrack(node['musicResponsiveListItemRenderer']);
      if (s != null && seen.add(s.videoId)) out.add(s);
    } else if (node.containsKey('playlistPanelVideoRenderer')) {
      final s = _parsePanelTrack(node['playlistPanelVideoRenderer']);
      if (s != null && seen.add(s.videoId)) out.add(s);
    } else if (node.containsKey('musicTwoRowItemRenderer')) {
      final s = _parseTwoRowTrack(node['musicTwoRowItemRenderer']);
      if (s != null && seen.add(s.videoId)) out.add(s);
    }

    for (final v in node.values) {
      _collectSongs(v, out, seen, limit: limit);
      if (out.length >= limit) return;
    }
  }

  void _collectPlaylists(
    dynamic node,
    List<UserPlaylist> out,
    Set<String> seenIds,
  ) {
    if (out.length >= 30 || node == null) return;
    if (node is List) {
      for (final item in node) {
        _collectPlaylists(item, out, seenIds);
      }
      return;
    }
    if (node is! Map) return;

    if (node.containsKey('musicTwoRowItemRenderer')) {
      final r = node['musicTwoRowItemRenderer'] as Map?;
      if (r != null) {
        final browseId = _str(r, ['navigationEndpoint', 'browseEndpoint', 'browseId']);
        final title = _runsText(r['title']);
        if (browseId.startsWith('VL') && title.isNotEmpty && seenIds.add(browseId)) {
          out.add(UserPlaylist(
            id: browseId,
            name: title,
            songs: const [],
            coverUrl: _extractThumb(r),
            isRemote: true,
          ));
        }
      }
    }

    for (final v in node.values) {
      _collectPlaylists(v, out, seenIds);
    }
  }

  Song? _parseResponsiveTrack(dynamic raw) {
    if (raw is! Map) return null;
    final videoId = _findFirstVideoId(raw);
    if (videoId.isEmpty) return null;
    final cols = raw['flexColumns'] as List?;
    if (cols == null || cols.isEmpty) return null;

    final title = _runsText(
      (cols[0] as Map?)?['musicResponsiveListItemFlexColumnRenderer']?['text'],
    );
    if (title.isEmpty) return null;

    String artist = 'YouTube Music';
    Duration? dur;
    if (cols.length > 1) {
      final runs = ((cols[1] as Map?)?['musicResponsiveListItemFlexColumnRenderer']
          ?['text']?['runs']) as List?;
      if (runs != null) {
        final parts = <String>[];
        for (final r in runs) {
          final t = (r as Map?)?['text']?.toString().trim() ?? '';
          if (t.isEmpty || t == '•' || t == '·' || t == ' - ') continue;
          final parsedDur = _parseDuration(t);
          if (parsedDur != null) {
            dur = parsedDur;
            continue;
          }
          if (t.toLowerCase().contains('ditonton') ||
              t.toLowerCase().contains('views') ||
              t.toLowerCase().contains('plays')) {
            continue;
          }
          parts.add(t);
        }
        if (parts.isNotEmpty) artist = parts.first;
      }
    }
    return Song(
      videoId: videoId,
      title: title,
      artist: artist,
      thumbnail: _extractThumb(raw),
      duration: dur,
    );
  }

  Song? _parsePanelTrack(dynamic raw) {
    if (raw is! Map) return null;
    final videoId = raw['videoId']?.toString() ?? '';
    final title = _runsText(raw['title']);
    if (videoId.isEmpty || title.isEmpty) return null;
    final artist = _runsText(raw['shortBylineText']).isNotEmpty
        ? _runsText(raw['shortBylineText'])
        : 'YouTube Music';
    final dur = _parseDuration(_runsText(raw['lengthText']));
    final thumbs = (raw['thumbnail']?['thumbnails']) as List?;
    final thumb = thumbs != null && thumbs.isNotEmpty
        ? (thumbs.last as Map)['url']?.toString()
        : null;
    return Song(
      videoId: videoId,
      title: title,
      artist: artist,
      thumbnail: thumb,
      duration: dur,
    );
  }

  Song? _parseTwoRowTrack(dynamic raw) {
    if (raw is! Map) return null;
    final videoId = _str(raw, ['navigationEndpoint', 'watchEndpoint', 'videoId']);
    if (videoId.isEmpty) return null;
    final title = _runsText(raw['title']);
    if (title.isEmpty) return null;
    final sub = _runsText(raw['subtitle']);
    final artist = sub.split('•').first.trim();
    return Song(
      videoId: videoId,
      title: title,
      artist: artist.isNotEmpty ? artist : 'YouTube Music',
      thumbnail: _extractThumb(raw),
    );
  }

  String _findFirstVideoId(dynamic node) {
    if (node is Map) {
      if (node['videoId'] is String && (node['videoId'] as String).length == 11) {
        return node['videoId'] as String;
      }
      for (final v in node.values) {
        final found = _findFirstVideoId(v);
        if (found.isNotEmpty) return found;
      }
    } else if (node is List) {
      for (final item in node) {
        final found = _findFirstVideoId(item);
        if (found.isNotEmpty) return found;
      }
    }
    return '';
  }

  String _extractThumb(Map raw) {
    final list = (raw['thumbnail']?['musicThumbnailRenderer']?['thumbnail']
            ?['thumbnails'] ??
        raw['thumbnailRenderer']?['musicThumbnailRenderer']?['thumbnail']
            ?['thumbnails']) as List?;
    if (list != null && list.isNotEmpty) {
      return (list.last as Map)['url']?.toString() ?? '';
    }
    return '';
  }

  String _str(Map raw, List<String> path) {
    dynamic cur = raw;
    for (final k in path) {
      if (cur is Map && cur.containsKey(k)) {
        cur = cur[k];
      } else {
        return '';
      }
    }
    return cur?.toString() ?? '';
  }

  String _runsText(dynamic obj) {
    if (obj is! Map) return '';
    final runs = obj['runs'] as List?;
    if (runs == null) return '';
    return runs.map((e) => (e as Map?)?['text']?.toString() ?? '').join().trim();
  }

  Duration? _parseDuration(String text) {
    final m = RegExp(r'^(\d+):(\d{2})(?::(\d{2}))?$').firstMatch(text.trim());
    if (m == null) return null;
    final a = int.parse(m.group(1)!);
    final b = int.parse(m.group(2)!);
    final c = m.group(3) != null ? int.parse(m.group(3)!) : null;
    return c != null
        ? Duration(hours: a, minutes: b, seconds: c)
        : Duration(minutes: a, seconds: b);
  }
}
