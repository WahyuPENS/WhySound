import 'package:flutter_test/flutter_test.dart';
import 'package:why_sound/models/eq_preset.dart';
import 'package:why_sound/services/innertube_service.dart';
import 'package:why_sound/services/lyrics_service.dart';
import 'package:why_sound/services/ytmusic_service.dart';

void main() {
  group('LyricsService', () {
    test('parses single, multi-timestamp, and unsorted LRC lines', () {
      const lrc = '''
[00:15.50]Second line
[00:05.00][01:02.125]Repeated chorus
[0:02]First line
[00:20.00]
plain text without timestamp
''';
      final parsed = LyricsService.parseSyncedLyrics(lrc);
      expect(parsed.length, 4);
      expect(parsed[0].time, const Duration(seconds: 2));
      expect(parsed[0].text, 'First line');
      expect(parsed[1].time, const Duration(seconds: 5));
      expect(parsed[1].text, 'Repeated chorus');
      expect(parsed[2].time, const Duration(seconds: 15, milliseconds: 500));
      expect(parsed[2].text, 'Second line');
      expect(
        parsed[3].time,
        const Duration(minutes: 1, seconds: 2, milliseconds: 125),
      );
      expect(parsed[3].text, 'Repeated chorus');
    });

    test('cleans YouTube noise from track title and artist', () {
      expect(
        LyricsService.cleanTrackTitle(
          'Melukis Senja (Official Music Video) feat. Artist | 4K',
        ),
        'Melukis Senja',
      );
      expect(
        LyricsService.cleanTrackTitle('Idol [Official Audio] (Lyrics)'),
        'Idol',
      );
      expect(LyricsService.cleanArtistName('Budi Doremi - Topic'), 'Budi Doremi');
      expect(LyricsService.cleanArtistName('YouTube Music'), '');
    });
  });

  group('YTMusicService validation', () {
    test('accepts only http/https URIs with non-empty host', () {
      expect(YTMusicService.parseValidHttpUri('resolve://W-7vL1Nuj8U'), isNull);
      expect(YTMusicService.parseValidHttpUri(''), isNull);
      expect(YTMusicService.parseValidHttpUri('https:///nohost'), isNull);
      expect(
        YTMusicService.parseValidHttpUri('https://rr1.googlevideo.com/videoplayback?itag=251')
            ?.host,
        'rr1.googlevideo.com',
      );
      expect(
        YTMusicService.parseValidHttpUri('http://example.com/audio.mp3')?.scheme,
        'http',
      );
    });

    test('strips headers forbidden by mpv_audio_kit', () {
      final safe = YTMusicService.sanitizeHeaders({
        'User-Agent': 'com.google.ios.youtube/20.10.4 (iPhone16,2; U;)',
        'X-Safe': 'WhySound/1.0',
        'Bad:Key': 'value',
        'Newline': 'abc\ndef',
        'Empty': '   ',
      });
      expect(safe, {'X-Safe': 'WhySound/1.0'});
    });
  });

  group('InnerTubeService.extractBestAudioUrl', () {
    test('picks highest-bitrate valid HTTPS audio format and skips video/ciphered', () {
      final payload = <String, dynamic>{
        'streamingData': {
          'adaptiveFormats': [
            {
              'mimeType': 'video/mp4; codecs="avc1"',
              'bitrate': 9999999,
              'url': 'https://rr1.googlevideo.com/video-only',
            },
            {
              'mimeType': 'audio/webm; codecs="opus"',
              'bitrate': 300000,
              'signatureCipher': 's=abc',
            },
            {
              'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
              'bitrate': 64000,
              'url': 'https://rr1.googlevideo.com/audio-low',
            },
            {
              'mimeType': 'audio/webm; codecs="opus"',
              'bitrate': 160000,
              'url': 'https://rr1.googlevideo.com/audio-high',
            },
            {
              'mimeType': 'audio/webm; codecs="opus"',
              'bitrate': 256000,
              'url': 'resolve://invalid-scheme',
            },
          ],
          'formats': [
            {
              'mimeType': 'video/mp4',
              'bitrate': 500000,
              'url': 'https://rr1.googlevideo.com/muxed',
            },
          ],
        },
      };
      expect(
        InnerTubeService.extractBestAudioUrl(payload),
        'https://rr1.googlevideo.com/audio-high',
      );
    });

    test('falls back to muxed formats when adaptiveFormats has no valid audio URL', () {
      final payload = <String, dynamic>{
        'streamingData': {
          'adaptiveFormats': [
            {
              'mimeType': 'audio/webm',
              'bitrate': 160000,
            },
          ],
          'formats': [
            {
              'mimeType': 'video/mp4',
              'bitrate': 400000,
              'url': 'https://rr1.googlevideo.com/muxed-fallback',
            },
          ],
        },
      };
      expect(
        InnerTubeService.extractBestAudioUrl(payload),
        'https://rr1.googlevideo.com/muxed-fallback',
      );
    });
  });

  group('EqPreset', () {
    test('all built-in presets have 18 bands and match accurately', () {
      expect(EqPreset.bandLabels.length, 18);
      for (final preset in EqPreset.builtIns) {
        expect(preset.gains.length, 18, reason: preset.name);
        expect(preset.matches(preset.gains, preset.preamp), isTrue);
      }
      final flat = EqPreset.builtIns.first;
      expect(flat.matches(EqPreset.flat(), 1.0), isFalse);
    });
  });
}
