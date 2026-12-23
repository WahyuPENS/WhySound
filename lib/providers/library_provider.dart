import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/song.dart';
import '../models/playlist_model.dart';
import '../services/storage_service.dart';
import '../services/innertube_service.dart';
import '../services/ytmusic_service.dart';

final storageProvider = Provider<StorageService>((_) => StorageService());
final innertubeProvider = Provider<InnerTubeService>((_) => InnerTubeService());
final ytServiceProvider = Provider<YTMusicService>((ref) {
  final s = YTMusicService();
  ref.onDispose(() => s.dispose());
  return s;
});

class LibraryState {
  final List<Song> favorites;
  final List<Song> history;
  final List<UserPlaylist> playlists;
  final List<String> searchHistory;
  final String ytCookie;
  final List<Song> ytLiked;
  final List<Song> ytHistory;
  final List<UserPlaylist> ytPlaylists;
  final bool syncingAccount;

  const LibraryState({
    this.favorites = const [],
    this.history = const [],
    this.playlists = const [],
    this.searchHistory = const [],
    this.ytCookie = '',
    this.ytLiked = const [],
    this.ytHistory = const [],
    this.ytPlaylists = const [],
    this.syncingAccount = false,
  });

  bool get isYtConnected => InnerTubeService.extractSapisid(ytCookie) != null;

  LibraryState copyWith({
    List<Song>? favorites,
    List<Song>? history,
    List<UserPlaylist>? playlists,
    List<String>? searchHistory,
    String? ytCookie,
    List<Song>? ytLiked,
    List<Song>? ytHistory,
    List<UserPlaylist>? ytPlaylists,
    bool? syncingAccount,
  }) =>
      LibraryState(
        favorites: favorites ?? this.favorites,
        history: history ?? this.history,
        playlists: playlists ?? this.playlists,
        searchHistory: searchHistory ?? this.searchHistory,
        ytCookie: ytCookie ?? this.ytCookie,
        ytLiked: ytLiked ?? this.ytLiked,
        ytHistory: ytHistory ?? this.ytHistory,
        ytPlaylists: ytPlaylists ?? this.ytPlaylists,
        syncingAccount: syncingAccount ?? this.syncingAccount,
      );
}

final libraryProvider =
    StateNotifierProvider<LibraryNotifier, LibraryState>((ref) {
  return LibraryNotifier(
    ref.read(storageProvider),
    ref.read(innertubeProvider),
    ref.read(ytServiceProvider),
  );
});

class LibraryNotifier extends StateNotifier<LibraryState> {
  final StorageService _storage;
  final InnerTubeService _innertube;
  final YTMusicService _yt;
  static const _cookieChannel = MethodChannel('com.whysound/cookies');

  LibraryNotifier(this._storage, this._innertube, this._yt)
      : super(const LibraryState()) {
    _loadAll();
  }

  Future<void> _loadAll() async {
    final favs = await _storage.loadFavorites();
    final hist = await _storage.loadHistory();
    final lists = await _storage.loadPlaylists();
    final searches = await _storage.loadSearchHistory();
    final cookie = await _storage.loadYtCookie();
    state = state.copyWith(
      favorites: favs,
      history: hist,
      playlists: lists,
      searchHistory: searches,
      ytCookie: cookie,
    );
    if (state.isYtConnected) {
      syncYtAccount();
    }
  }

  Future<void> toggleFavorite(Song song) async {
    final exists = state.favorites.any((s) => s.videoId == song.videoId);
    final updated = exists
        ? state.favorites.where((s) => s.videoId != song.videoId).toList()
        : [song, ...state.favorites];
    state = state.copyWith(favorites: updated);
    await _storage.saveFavorites(updated);
  }

  Future<void> recordHistory(Song song) async {
    final updated = [
      song,
      ...state.history.where((s) => s.videoId != song.videoId),
    ].take(40).toList();
    state = state.copyWith(history: updated);
    await _storage.saveHistory(updated);
  }

  Future<void> addSearchQuery(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    final updated = [q, ...state.searchHistory.where((e) => e != q)]
        .take(12)
        .toList();
    state = state.copyWith(searchHistory: updated);
    await _storage.saveSearchHistory(updated);
  }

  Future<void> removeSearchQuery(String query) async {
    final updated = state.searchHistory.where((e) => e != query).toList();
    state = state.copyWith(searchHistory: updated);
    await _storage.saveSearchHistory(updated);
  }

  Future<void> createPlaylist(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final pl = UserPlaylist(
      id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: clean,
      songs: const [],
    );
    final updated = [pl, ...state.playlists];
    state = state.copyWith(playlists: updated);
    await _storage.savePlaylists(updated);
  }

  Future<UserPlaylist> importPlaylistFromUrl(String url) async {
    final imported = await _yt.importYoutubePlaylist(url);
    final updated = [imported, ...state.playlists];
    state = state.copyWith(playlists: updated);
    await _storage.savePlaylists(updated);
    return imported;
  }

  Future<void> addSongToPlaylist(String playlistId, Song song) async {
    final updated = state.playlists.map((pl) {
      if (pl.id != playlistId) return pl;
      if (pl.songs.any((s) => s.videoId == song.videoId)) return pl;
      return pl.copyWith(songs: [...pl.songs, song]);
    }).toList();
    state = state.copyWith(playlists: updated);
    await _storage.savePlaylists(updated);
  }

  Future<void> removeSongFromPlaylist(String playlistId, String videoId) async {
    final updated = state.playlists.map((pl) {
      if (pl.id != playlistId) return pl;
      return pl.copyWith(
        songs: pl.songs.where((s) => s.videoId != videoId).toList(),
      );
    }).toList();
    state = state.copyWith(playlists: updated);
    await _storage.savePlaylists(updated);
  }

  Future<void> deletePlaylist(String playlistId) async {
    final updated = state.playlists.where((p) => p.id != playlistId).toList();
    state = state.copyWith(playlists: updated);
    await _storage.savePlaylists(updated);
  }

  Future<void> saveYtCookie(String cookie) async {
    await _storage.saveYtCookie(cookie);
    state = state.copyWith(ytCookie: cookie);
    if (state.isYtConnected) {
      await syncYtAccount();
    }
  }

  Future<void> disconnectYtAccount() async {
    try {
      await _cookieChannel.invokeMethod('clearCookies');
    } catch (_) {}
    await _storage.saveYtCookie('');
    state = state.copyWith(
      ytCookie: '',
      ytLiked: const [],
      ytHistory: const [],
      ytPlaylists: const [],
    );
  }

  Future<void> syncYtAccount() async {
    if (!state.isYtConnected || state.syncingAccount) return;
    state = state.copyWith(syncingAccount: true);
    try {
      final cookie = state.ytCookie;
      final results = await Future.wait([
        _innertube.browseTracks('VLLM', cookie: cookie, limit: 40),
        _innertube.browseTracks('FEmusic_history', cookie: cookie, limit: 30),
        _innertube.browseAccountPlaylists(cookie),
      ]);
      state = state.copyWith(
        ytLiked: results[0] as List<Song>,
        ytHistory: results[1] as List<Song>,
        ytPlaylists: results[2] as List<UserPlaylist>,
        syncingAccount: false,
      );
    } catch (_) {
      state = state.copyWith(syncingAccount: false);
    }
  }

  Future<List<Song>> loadRemotePlaylistSongs(String browseId) async {
    if (!state.isYtConnected) return const [];
    return _innertube.browseTracks(browseId, cookie: state.ytCookie, limit: 60);
  }
}
