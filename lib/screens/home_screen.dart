import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/playlist_model.dart';
import '../models/song.dart';
import '../providers/home_feed_provider.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../widgets/mini_player.dart';
import '../widgets/song_actions_sheet.dart';
import '../widgets/track_cover.dart';
import 'player_screen.dart';
import 'playlist_detail_screen.dart';
import 'yt_login_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}


class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _searchController = TextEditingController();
  int _tabIndex = 0;
  int _libraryIndex = 0;
  List<Song> _searchResults = const [];
  bool _searching = false;
  String? _searchError;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final songs = await ref.read(ytServiceProvider).searchSongs(clean);
      await ref.read(libraryProvider.notifier).addSearchQuery(clean);
      if (mounted) {
        setState(() {
          _searchResults = songs;
          _searching = false;
          if (songs.isEmpty) _searchError = 'Tidak ada lagu yang ditemukan.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _searching = false;
          _searchError = 'Pencarian gagal. Periksa koneksi internet Anda.';
        });
      }
    }
  }

  void _playSongs(List<Song> songs, int index) {
    if (songs.isEmpty) return;
    ref.read(playerProvider).openQueue(songs, startIndex: index);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PlayerScreen()),
    );
  }

  void _openPlaylist(UserPlaylist playlist) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlaylistDetailScreen(playlist: playlist),
      ),
    );
  }

  Widget _songTile(Song song, List<Song> queue, int index) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
      leading: TrackCover(url: song.bestThumbnail, size: 48, radius: 9),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: Text(
        song.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
      ),
      onTap: () => _playSongs(queue, index),
      trailing: IconButton(
        icon: const Icon(Icons.more_vert_rounded, color: Colors.white70),
        onPressed: () => showSongActionsSheet(context, ref, song),
      ),
    );
  }

  Widget _sectionTitle(String title, {VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 14, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (onTap != null)
              TextButton(onPressed: onTap, child: const Text('Lihat semua')),
          ],
        ),
      );

  Widget _buildHome() {
    final feed = ref.watch(homeFeedProvider);
    return RefreshIndicator(
      onRefresh: () => ref.read(homeFeedProvider.notifier).refresh(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'WhySound',
                      style:
                          TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hubungkan YouTube Music',
                    icon: const Icon(Icons.account_circle_outlined),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const YtLoginScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                scrollDirection: Axis.horizontal,
                itemCount: homeMoods.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) => ChoiceChip(
                  label: Text(homeMoods[index].label),
                  selected: feed.moodIndex == index,
                  onSelected: (_) =>
                      ref.read(homeFeedProvider.notifier).selectMood(index),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _sectionTitle(
              feed.fromPersonalAccount ? 'Pilihan untukmu' : 'Pilihan cepat',
            ),
          ),
          if (feed.loading && feed.quickPicks.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Center(
                  child: CircularProgressIndicator(
                    color: Color(0xFF7DD3FC),
                  ),
                ),
              ),
            )
          else if (feed.quickPicks.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Text(
                  'Musik belum tersedia. Tarik ke bawah untuk mencoba lagi.',
                  style: TextStyle(color: Color(0xFF9CA3AF)),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) =>
                    _songTile(feed.quickPicks[index], feed.quickPicks, index),
                childCount: feed.quickPicks.length,
              ),
            ),
          SliverToBoxAdapter(child: _sectionTitle('Jelajahi')),
          if (feed.discover.isNotEmpty)
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) =>
                    _songTile(feed.discover[index], feed.discover, index),
                childCount: feed.discover.length,
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    final history = ref.watch(libraryProvider).searchHistory;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: 'Cari lagu atau artis',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                tooltip: 'Cari',
                icon: const Icon(Icons.arrow_forward_rounded),
                onPressed: () => _search(_searchController.text),
              ),
              filled: true,
              fillColor: const Color(0xFF171B24),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (_searching)
          const LinearProgressIndicator(color: Color(0xFF7DD3FC)),
        if (_searchError != null)
          Padding(
            padding: const EdgeInsets.all(18),
            child: Text(
              _searchError!,
              style: const TextStyle(color: Color(0xFF9CA3AF)),
            ),
          ),
        Expanded(
          child: _searchResults.isNotEmpty
              ? ListView.builder(
                  itemCount: _searchResults.length,
                  itemBuilder: (_, index) =>
                      _songTile(_searchResults[index], _searchResults, index),
                )
              : history.isEmpty
                  ? const Center(
                      child: Text(
                        'Cari musik dari YouTube',
                        style: TextStyle(color: Color(0xFF9CA3AF)),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(top: 8),
                      children: [
                        _sectionTitle('Pencarian terakhir'),
                        for (final query in history)
                          ListTile(
                            leading: const Icon(Icons.history_rounded),
                            title: Text(query),
                            onTap: () {
                              _searchController.text = query;
                              _search(query);
                            },
                            trailing: IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => ref
                                  .read(libraryProvider.notifier)
                                  .removeSearchQuery(query),
                            ),
                          ),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildLibrary() {
    final library = ref.watch(libraryProvider);
    final playlists = library.playlists;
    final songs = switch (_libraryIndex) {
      0 => library.favorites,
      1 => library.history,
      _ => const <Song>[],
    };

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Koleksi Anda',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Hubungkan YouTube Music',
                  icon: const Icon(Icons.account_circle_outlined),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const YtLoginScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 48,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(['Favorit', 'Riwayat', 'Playlist'][i]),
                      selected: _libraryIndex == i,
                      onSelected: (_) => setState(() => _libraryIndex = i),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_libraryIndex == 2) ...[
          if (playlists.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'Belum ada playlist. Simpan lagu ke playlist dari menu lagu.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF9CA3AF)),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final playlist = playlists[index];
                  return ListTile(
                    leading: TrackCover(
                      url: playlist.bestCover,
                      size: 48,
                      radius: 9,
                    ),
                    title: Text(playlist.name),
                    subtitle: Text(
                      '${playlist.songs.length} lagu',
                      style: const TextStyle(color: Color(0xFF9CA3AF)),
                    ),
                    onTap: () => _openPlaylist(playlist),
                  );
                },
                childCount: playlists.length,
              ),
            ),
        ] else if (songs.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                _libraryIndex == 0
                    ? 'Lagu favorit Anda akan muncul di sini.'
                    : 'Lagu yang Anda putar akan muncul di sini.',
                style: const TextStyle(color: Color(0xFF9CA3AF)),
              ),
            ),
          )
        else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _songTile(songs[index], songs, index),
              childCount: songs.length,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: IndexedStack(
                index: _tabIndex,
                children: [
                  _buildHome(),
                  _buildSearch(),
                  _buildLibrary(),
                ],
              ),
            ),
            const MiniPlayer(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (index) => setState(() => _tabIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            label: 'Cari',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music_rounded),
            label: 'Koleksi',
          ),
        ],
      ),
    );
  }
}