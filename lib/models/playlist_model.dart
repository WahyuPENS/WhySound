import 'song.dart';

class UserPlaylist {
  final String id;
  final String name;
  final List<Song> songs;
  final String? coverUrl;
  final bool isRemote;

  const UserPlaylist({
    required this.id,
    required this.name,
    required this.songs,
    this.coverUrl,
    this.isRemote = false,
  });

  String get bestCover {
    if (coverUrl != null && coverUrl!.isNotEmpty) return coverUrl!;
    if (songs.isNotEmpty) return songs.first.bestThumbnail;
    return '';
  }

  UserPlaylist copyWith({
    String? name,
    List<Song>? songs,
    String? coverUrl,
  }) =>
      UserPlaylist(
        id: id,
        name: name ?? this.name,
        songs: songs ?? this.songs,
        coverUrl: coverUrl ?? this.coverUrl,
        isRemote: isRemote,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'coverUrl': coverUrl,
        'songs': songs.map((s) => s.toJson()).toList(),
      };

  factory UserPlaylist.fromJson(Map<String, dynamic> j) => UserPlaylist(
        id: j['id'] as String,
        name: j['name'] as String,
        coverUrl: j['coverUrl'] as String?,
        songs: ((j['songs'] as List?) ?? const [])
            .map((e) => Song.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
