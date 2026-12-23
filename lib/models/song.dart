class Song {
  final String videoId;
  final String title;
  final String artist;
  final String? thumbnail;
  final Duration? duration;

  const Song({
    required this.videoId,
    required this.title,
    required this.artist,
    this.thumbnail,
    this.duration,
  });

  String get bestThumbnail {
    final t = thumbnail?.trim() ?? '';
    if (t.isNotEmpty) {
      return t
          .replaceAll(RegExp(r'w\d+-h\d+'), 'w544-h544')
          .replaceAll(RegExp(r'=s\d+-c'), '=s544-c');
    }
    return 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';
  }

  Map<String, dynamic> toJson() => {
        'videoId': videoId,
        'title': title,
        'artist': artist,
        'thumbnail': thumbnail,
        'duration': duration?.inMilliseconds,
      };

  factory Song.fromJson(Map<String, dynamic> j) => Song(
        videoId: j['videoId'] as String,
        title: j['title'] as String,
        artist: j['artist'] as String,
        thumbnail: j['thumbnail'] as String?,
        duration: j['duration'] != null
            ? Duration(milliseconds: (j['duration'] as num).toInt())
            : null,
      );

  @override
  bool operator ==(Object other) => other is Song && other.videoId == videoId;

  @override
  int get hashCode => videoId.hashCode;
}
