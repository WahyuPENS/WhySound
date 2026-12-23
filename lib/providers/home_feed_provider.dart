import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/song.dart';
import '../services/innertube_service.dart';
import '../services/ytmusic_service.dart';
import 'library_provider.dart';

class MoodCategory {
  final String label;
  final String quickQuery;
  final String discoverQuery;
  const MoodCategory(this.label, this.quickQuery, this.discoverQuery);
}

const homeMoods = [
  MoodCategory('Untukmu', 'lagu hits indonesia populer 2025 audio', 'top global music hits official audio'),
  MoodCategory('Indo', 'lagu pop indonesia terbaru enak didengar', 'indie indonesia santai official audio'),
  MoodCategory('Santai', 'chill acoustic indie vibes audio', 'late night chill r&b playlist audio'),
  MoodCategory('J-Pop', 'jpop anime opening hits official audio', 'yoasobi ado kenshi yonezu official audio'),
  MoodCategory('Lo-Fi', 'lofi hip hop study beats chill', 'japanese city pop aesthetic audio'),
  MoodCategory('Rock', 'alternative rock hits official audio', 'j-rock one ok rock official audio'),
  MoodCategory('Fokus', 'instrumental piano ambient focus music', 'soundtrack epic orchestral game ost'),
  MoodCategory('Energik', 'phonk edm workout hype music audio', 'kpop hype hits official audio'),
];

class HomeFeedState {
  final int moodIndex;
  final List<Song> quickPicks;
  final List<Song> discover;
  final bool loading;
  final bool fromPersonalAccount;

  const HomeFeedState({
    this.moodIndex = 0,
    this.quickPicks = const [],
    this.discover = const [],
    this.loading = true,
    this.fromPersonalAccount = false,
  });

  HomeFeedState copyWith({
    int? moodIndex,
    List<Song>? quickPicks,
    List<Song>? discover,
    bool? loading,
    bool? fromPersonalAccount,
  }) =>
      HomeFeedState(
        moodIndex: moodIndex ?? this.moodIndex,
        quickPicks: quickPicks ?? this.quickPicks,
        discover: discover ?? this.discover,
        loading: loading ?? this.loading,
        fromPersonalAccount: fromPersonalAccount ?? this.fromPersonalAccount,
      );
}

final homeFeedProvider =
    StateNotifierProvider<HomeFeedNotifier, HomeFeedState>((ref) {
  return HomeFeedNotifier(
    ref,
    ref.read(ytServiceProvider),
    ref.read(innertubeProvider),
  );
});

class HomeFeedNotifier extends StateNotifier<HomeFeedState> {
  final Ref _ref;
  final YTMusicService _yt;
  final InnerTubeService _innertube;
  final Map<int, ({List<Song> quick, List<Song> discover, bool personal})> _cache = {};

  HomeFeedNotifier(this._ref, this._yt, this._innertube)
      : super(const HomeFeedState()) {
    loadMood(0);
  }

  Future<void> selectMood(int index) async {
    if (index == state.moodIndex && state.quickPicks.isNotEmpty) return;
    await loadMood(index);
  }

  Future<void> refresh() async {
    _cache.remove(state.moodIndex);
    await loadMood(state.moodIndex, force: true);
  }

  Future<void> loadMood(int index, {bool force = false}) async {
    final safeIdx = index.clamp(0, homeMoods.length - 1);
    if (!force && _cache.containsKey(safeIdx)) {
      final c = _cache[safeIdx]!;
      state = state.copyWith(
        moodIndex: safeIdx,
        quickPicks: c.quick,
        discover: c.discover,
        fromPersonalAccount: c.personal,
        loading: false,
      );
      return;
    }

    state = state.copyWith(moodIndex: safeIdx, loading: true);
    final mood = homeMoods[safeIdx];
    final lib = _ref.read(libraryProvider);

    try {
      // Jika tab "Untukmu" & akun YT Music terhubung, tarik feed personal dulu
      if (safeIdx == 0 && lib.isYtConnected) {
        final personal = await _innertube.browseTracks(
          'FEmusic_home',
          cookie: lib.ytCookie,
          limit: 24,
        );
        if (personal.length >= 8) {
          final quick = personal.take(12).toList();
          final disc = personal.skip(12).take(12).toList();
          _cache[safeIdx] = (quick: quick, discover: disc, personal: true);
          state = state.copyWith(
            quickPicks: quick,
            discover: disc,
            fromPersonalAccount: true,
            loading: false,
          );
          return;
        }
      }

      // Jalur cepat tanpa login (tetap hidup & segar)
      final res = await Future.wait([
        _yt.searchSongs(mood.quickQuery, limit: 12),
        _yt.searchSongs(mood.discoverQuery, limit: 10),
      ]);
      final quick = res[0];
      final quickIds = quick.map((e) => e.videoId).toSet();
      final disc = res[1].where((e) => !quickIds.contains(e.videoId)).toList();

      _cache[safeIdx] = (quick: quick, discover: disc, personal: false);
      state = state.copyWith(
        quickPicks: quick,
        discover: disc,
        fromPersonalAccount: false,
        loading: false,
      );
    } catch (_) {
      state = state.copyWith(loading: false);
    }
  }
}
