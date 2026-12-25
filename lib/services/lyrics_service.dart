import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/song.dart';

class LyricsLine {
  final Duration time;
  final String text;

  const LyricsLine({required this.time, required this.text});
}

class LyricsResult {
  final String plain;
  final List<LyricsLine> synced;

  const LyricsResult({this.plain = '', this.synced = const []});

  bool get isEmpty => plain.trim().isEmpty && synced.isEmpty;
  bool get hasSynced => synced.isNotEmpty;
}

class LyricsService {
  static final _noiseParens = RegExp(
    r'[\(\[]\s*(?:official\s*(?:music\s*)?(?:video|audio|lyric(?:s)?|visualizer|mv|hd|4k)|lyric(?:s)?(?:\s*video)?|audio\s*only|music\s*video|mv|pv|live(?:\s+at[^)\]]*)?|explicit|clean|remaster(?:ed)?(?:\s+\d{4})?|full\s*(?:song|audio|ver(?:sion)?)|hd|4k|hq|karaoke|instrumental|speed\s*up|slowed(?:\s*\+?\s*reverb)?)\s*[\)\]]',
    caseSensitive: false,
  );
  static final _featRegex = RegExp(
    r'[\(\[]?\s*(?:feat\.?|ft\.?|featuring)\s+[^()\[\]|–-]+[\)\]]?',
    caseSensitive: false,
  );
  static final _lrcTagRegex = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  static final _topicSuffix = RegExp(r'\s*-\s*topic\s*$', caseSensitive: false);
  static final _vevoSuffix = RegExp(r'\s*vevo\s*$', caseSensitive: false);

  Future<LyricsResult> fetchLyrics(Song song) async {
    final cleanTitle = cleanTrackTitle(song.title);
    final cleanArtist = cleanArtistName(song.artist);
    final queryTitle = cleanTitle.isNotEmpty ? cleanTitle : song.title.trim();

    if (queryTitle.isEmpty) return const LyricsResult();

    // 1. Structured track_name + artist_name search.
    if (cleanArtist.isNotEmpty) {
      final structured = await _queryLrclib({
        'track_name': queryTitle,
        'artist_name': cleanArtist,
      });
      if (!structured.isEmpty) return structured;
    }

    // 2. Fallback free-text search (handles "Artist - Title" video titles).
    final combined = cleanArtist.isNotEmpty &&
            !queryTitle.toLowerCase().contains(cleanArtist.toLowerCase())
        ? '$queryTitle $cleanArtist'
        : queryTitle;
    final fallback = await _queryLrclib({'q': combined});
    if (!fallback.isEmpty) return fallback;

    // 3. Final fallback with title only.
    if (queryTitle != combined) {
      return _queryLrclib({'q': queryTitle});
    }
    return const LyricsResult();
  }

  Future<LyricsResult> _queryLrclib(Map<String, String> params) async {
    try {
      final uri = Uri.https('lrclib.net', '/api/search', params);
      final response = await http
          .get(
            uri,
            headers: const {'User-Agent': 'WhySound/1.0'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) return const LyricsResult();
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const LyricsResult();

      LyricsResult? plainFallback;
      for (final item in decoded) {
        if (item is! Map) continue;
        final syncedRaw = item['syncedLyrics']?.toString() ?? '';
        final plainRaw = item['plainLyrics']?.toString().trim() ?? '';
        final synced = parseSyncedLyrics(syncedRaw);
        if (synced.isNotEmpty) {
          return LyricsResult(plain: plainRaw, synced: synced);
        }
        if (plainFallback == null && plainRaw.isNotEmpty) {
          plainFallback = LyricsResult(plain: plainRaw);
        }
      }
      return plainFallback ?? const LyricsResult();
    } catch (_) {
      return const LyricsResult();
    }
  }

  /// Cleans common YouTube title noise before querying LRCLIB.
  static String cleanTrackTitle(String raw) {
    var title = raw.trim();
    if (title.isEmpty) return '';

    // Drop trailing pipe sections such as "| Official Video".
    if (title.contains('|')) {
      title = title.split('|').first.trim();
    }
    title = title.replaceAll(_noiseParens, ' ');
    title = title.replaceAll(_featRegex, ' ');

    // Remove trailing separator artifacts.
    title = title.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    title = title.replaceAll(RegExp(r'[\s\-–—]+$'), '').trim();
    return title;
  }

  /// Cleans auto-generated YouTube channel suffixes like "- Topic" or "VEVO".
  static String cleanArtistName(String raw) {
    var artist = raw.trim();
    artist = artist.replaceAll(_topicSuffix, '');
    artist = artist.replaceAll(_vevoSuffix, '');
    artist = artist.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    if (artist.toLowerCase() == 'youtube music') return '';
    return artist;
  }

  /// Parses LRC-formatted synced lyrics, including multi-timestamp lines.
  static List<LyricsLine> parseSyncedLyrics(String raw) {
    if (raw.trim().isEmpty) return const [];
    final lines = <LyricsLine>[];

    for (final rawLine in raw.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final matches = _lrcTagRegex.allMatches(line).toList();
      if (matches.isEmpty) continue;

      final text = line.replaceAll(_lrcTagRegex, '').trim();
      if (text.isEmpty) continue;

      for (final m in matches) {
        final minutes = int.tryParse(m.group(1)!) ?? 0;
        final seconds = int.tryParse(m.group(2)!) ?? 0;
        final frac = m.group(3) ?? '';
        final millis = switch (frac.length) {
          0 => 0,
          1 => (int.tryParse(frac) ?? 0) * 100,
          2 => (int.tryParse(frac) ?? 0) * 10,
          _ => int.tryParse(frac.substring(0, 3)) ?? 0,
        };
        lines.add(
          LyricsLine(
            time: Duration(
              minutes: minutes,
              seconds: seconds,
              milliseconds: millis,
            ),
            text: text,
          ),
        );
      }
    }

    lines.sort((a, b) => a.time.compareTo(b.time));
    return lines;
  }
}
