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
  Future<LyricsResult> fetchLyrics(Song song) async {
    try {
      final uri = Uri.https('lrclib.net', '/api/search', {
        'track_name': song.title,
        'artist_name': song.artist,
      });
      final response = await http
          .get(uri, headers: const {'User-Agent': 'WhySound/1.0'})
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return const LyricsResult();

      final results = jsonDecode(response.body);
      if (results is! List) return const LyricsResult();

      for (final item in results) {
        if (item is! Map<String, dynamic>) continue;
        final synced = _parseSynced(item['syncedLyrics']?.toString() ?? '');
        final plain = item['plainLyrics']?.toString().trim() ?? '';
        if (synced.isNotEmpty || plain.isNotEmpty) {
          return LyricsResult(
            plain: plain,
            synced: synced,
          );
        }
      }
    } catch (_) {
      return const LyricsResult();
    }
    return const LyricsResult();
  }

  List<LyricsLine> _parseSynced(String lyrics) {
    final lines = <LyricsLine>[];
    final pattern = RegExp(r'\[(\d{2}):(\d{2})(?:\.(\d{1,3}))?\](.*)');
    for (final line in lyrics.split('\n')) {
      final match = pattern.firstMatch(line.trim());
      if (match == null) continue;
      final minutes = int.tryParse(match.group(1)!) ?? 0;
      final seconds = int.tryParse(match.group(2)!) ?? 0;
      final fraction = match.group(3) ?? '';
      final milliseconds = fraction.isEmpty
          ? 0
          : int.parse(fraction.padRight(3, '0'));
      final text = match.group(4)!.trim();
      if (text.isEmpty) continue;
      lines.add(LyricsLine(
        time: Duration(
          minutes: minutes,
          seconds: seconds,
          milliseconds: milliseconds,
        ),
        text: text,
      ));
    }
    lines.sort((a, b) => a.time.compareTo(b.time));
    return lines;
  }
}