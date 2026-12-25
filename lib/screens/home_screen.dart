import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/playlist_model.dart';
import '../models/song.dart';
import '../providers/home_feed_provider.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/mini_player.dart';
import '../widgets/song_actions_sheet.dart';
import '../widgets/track_cover.dart';
import 'equalizer_screen.dart';
import 'player_screen.dart';
import 'playlist_detail_screen.dart';
import 'yt_login_screen.dart';

class _QuickGenre {
  final String title;
  final String query;
  final List<Color> colors;
  const _QuickGenre(this.title, this.query, this.colors);
}

const _quickGenres = [
  _QuickGenre('Pop Indo', 'pop indonesia terbaru official audio', [Color(0xFF0F4C81), Color(0xFF1B263B)]),
  _QuickGenre('J-Pop & Anime', 'jpop anime opening official audio', [Color(0xFF7B2CBF), Color(0xFF240046)]),
  _QuickGenre('Lo-Fi Santai', 'lofi hip hop chill beats study', [Color(0xFF2D6A4F), Color(0xFF1B4332)]),
  _QuickGenre('Acoustic Indie', 'indie acoustic chill indonesia audio', [Color(0xFFB5651D), Color(0xFF3D220D)]),
  _QuickGenre('Rock & Alt', 'alternative rock hits official audio', [Color(0xFF9B2226), Color(0xFF3B0D11)]),
  _QuickGenre('Fokus Kerja', 'instrumental piano ambient focus', [Color(0xFF335C67), Color(0xFF16272E)]),
  _QuickGenre('City Pop', 'japanese city pop classic audio', [Color(0xFFC9184A), Color(0xFF4A0A22)]),
  _QuickGenre('Energik', 'edm workout hype music official audio', [Color(0xFF0077B6), Color(0xFF03045E)]),
];

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _searchCtrl = TextEditingController();
  final _quickPageCtrl = PageController(viewportFraction: 0.90);

  int _tabIndex = 0;
  int _libraryTab = 0;
  bool _searching = false;
  bool _importingPlaylist = false;
  String? _searchError;
  List<Song> _searchResults = [];
  StreamSubscription<String>? _errSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _errSub = ref.read(playerProvider).errorStream.listen((msg) {
        if (!mounted || msg.trim().isEmpty) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(msg)));
      });
    });
  }

  @override
  void dispose() {
    _errSub?.cancel();
    _searchCtrl.dispose();
    _quickPageCtrl.dispose();
    super.dispose();
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 11) return 'Selamat pagi';
    if (hour < 15) return 'Selamat siang';
    if (hour < 19) return 'Selamat sore';
    return 'Selamat malam';
  }

  String _fmtDuration(Duration? d) {
    if (d == null || d <= Duration.zero) return '';
    final m = d.inMinutes.remainder(60).toString();
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:${m.padLeft(2, '0')}:$s' : '$m:$s';
  }

  Future<void> _performSearch(String raw) async {
    final query = raw.trim();
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _searchError = null;
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _searchError = null;
    });
    await ref.read(libraryProvider.notifier).addSearchQuery(query);

    try {
      final results = await ref.read(ytServiceProvider).searchSongs(query, limit: 25);
      if (!mounted) return;
      setState(() {
        _searchResults = results;
        _searching = false;
        if (results.isEmpty) {
          _searchError = 'Tidak ditemukan hasil untuk "$query"';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searchError = 'Gagal mencari lagu: $e';
      });
    }
  }

  void _playQueue(List<Song> songs, int index) {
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
      MaterialPageRoute(builder: (_) => PlaylistDetailScreen(playlist: playlist)),
    );
  }

  Future<void> _openYtLogin() async {
    final connected = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const YtLoginScreen()),
    );
    if (connected == true && mounted) {
      ref.read(homeFeedProvider.notifier).refresh();
    }
  }

  Future<void> _createPlaylistDialog() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151821),
        title: const Text('Buat Playlist Baru'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nama playlist...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF7DD3FC),
              foregroundColor: const Color(0xFF090B0F),
            ),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Buat'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.isNotEmpty) {
      await ref.read(libraryProvider.notifier).createPlaylist(name);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Playlist "$name" dibuat')),
        );
      }
    }
  }

  Future<void> _importPlaylistDialog() async {
    final ctrl = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151821),
        title: const Text('Impor Playlist YouTube'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Tempel URL atau ID playlist YouTube...',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF7DD3FC),
              foregroundColor: const Color(0xFF090B0F),
            ),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Impor'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (url == null || url.isEmpty) return;

    setState(() => _importingPlaylist = true);
    try {
      final pl = await ref.read(libraryProvider.notifier).importPlaylistFromUrl(url);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Berhasil impor "${pl.name}" (${pl.songs.length} lagu)')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal impor playlist: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _importingPlaylist = false);
    }
  }

  Future<void> _confirmDeletePlaylist(UserPlaylist playlist) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151821),
        title: const Text('Hapus Playlist?'),
        content: Text('Playlist "${playlist.name}" akan dihapus dari penyimpanan lokal.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFB7185)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(libraryProvider.notifier).deletePlaylist(playlist.id);
    }
  }

  Widget _sectionHeader(String title, {String? subtitle, Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      subtitle.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.1,
                        color: Color(0xFF7DD3FC),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFF3F4F6),
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _songTile(Song song, List<Song> queue, int index, {bool showDuration = false}) {
    final durText = showDuration ? _fmtDuration(song.duration) : '';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
      leading: TrackCover(url: song.bestThumbnail, size: 50, radius: 10),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: Text(
        durText.isNotEmpty ? '${song.artist} • $durText' : song.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
      ),
      onTap: () => _playQueue(queue, index),
      trailing: IconButton(
        icon: const Icon(Icons.more_vert_rounded, color: Colors.white60, size: 20),
        onPressed: () => showSongActionsSheet(context, ref, song),
      ),
    );
  }

  Widget _buildHomeTab() {
    final feed = ref.watch(homeFeedProvider);
    final lib = ref.watch(libraryProvider);

    final replaySongs = (lib.history.isNotEmpty ? lib.history : lib.ytHistory)
        .take(6)
        .toList();
    final quickPages = (feed.quickPicks.length / 4).ceil();

    return RefreshIndicator(
      color: const Color(0xFF7DD3FC),
      backgroundColor: const Color(0xFF151821),
      onRefresh: () => ref.read(homeFeedProvider.notifier).refresh(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _greeting(),
                          style: const TextStyle(
                            color: Color(0xFF9CA3AF),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 1),
                        const Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              'WhySound',
                              style: TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'v1.0',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF7DD3FC),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const Text(
                          'by : wahyu wardana',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Equalizer 18-Band',
                    icon: const Icon(Icons.tune_rounded, color: Colors.white70),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const EqualizerScreen()),
                    ),
                  ),
                  Stack(
                    children: [
                      IconButton(
                        tooltip: lib.isYtConnected
                            ? 'YT Music terhubung'
                            : 'Hubungkan YouTube Music',
                        icon: const Icon(Icons.account_circle_outlined, size: 27),
                        onPressed: _openYtLogin,
                      ),
                      if (lib.isYtConnected)
                        Positioned(
                          right: 10,
                          top: 10,
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: const Color(0xFF34D399),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF090B0F),
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Mood / Genre chips
          SliverToBoxAdapter(
            child: SizedBox(
              height: 44,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                scrollDirection: Axis.horizontal,
                itemCount: homeMoods.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final selected = feed.moodIndex == i;
                  return ChoiceChip(
                    label: Text(
                      homeMoods[i].label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                        color: selected ? const Color(0xFF090B0F) : Colors.white,
                      ),
                    ),
                    selected: selected,
                    showCheckmark: false,
                    selectedColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(99),
                    ),
                    onSelected: (_) => ref.read(homeFeedProvider.notifier).selectMood(i),
                  );
                },
              ),
            ),
          ),

          // Putar lagi (2-column compact grid)
          if (replaySongs.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _sectionHeader('Putar lagi'),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 3.1,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final s = replaySongs[i];
                    return Material(
                      color: Colors.white.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(10),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _playQueue(replaySongs, i),
                        child: Row(
                          children: [
                            TrackCover(url: s.bestThumbnail, size: 54, radius: 0),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Text(
                                  s.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.8,
                                    fontWeight: FontWeight.w600,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  childCount: replaySongs.length,
                ),
              ),
            ),
          ],

          // Pilihan cepat (4-row horizontal paginated list)
          SliverToBoxAdapter(
            child: _sectionHeader(
              feed.fromPersonalAccount ? 'Dipilih untukmu' : 'Pilihan cepat',
              subtitle: feed.fromPersonalAccount ? 'Akun YouTube Music' : homeMoods[feed.moodIndex].label,
            ),
          ),
          if (feed.loading && feed.quickPicks.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFF7DD3FC)),
                ),
              ),
            )
          else if (feed.quickPicks.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Text(
                  'Katalog belum berhasil dimuat. Tarik ke bawah untuk memuat ulang.',
                  style: TextStyle(color: Color(0xFF9CA3AF)),
                ),
              ),
            )
          else
            SliverToBoxAdapter(
              child: SizedBox(
                height: 276,
                child: PageView.builder(
                  controller: _quickPageCtrl,
                  padEnds: false,
                  itemCount: quickPages,
                  itemBuilder: (context, pageIdx) {
                    final start = pageIdx * 4;
                    final end = (start + 4).clamp(0, feed.quickPicks.length);
                    return Padding(
                      padding: EdgeInsets.only(left: pageIdx == 0 ? 12 : 4, right: 4),
                      child: Column(
                        children: [
                          for (var idx = start; idx < end; idx++)
                            Expanded(
                              child: _songTile(
                                feed.quickPicks[idx],
                                feed.quickPicks,
                                idx,
                              ),
                            ),
                          for (var pad = end - start; pad < 4; pad++)
                            const Spacer(),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),

          // Eksplorasi (large square card carousel)
          if (feed.discover.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _sectionHeader('Eksplorasi'),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 214,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  scrollDirection: Axis.horizontal,
                  itemCount: feed.discover.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                  itemBuilder: (context, i) {
                    final s = feed.discover[i];
                    return GestureDetector(
                      onTap: () => _playQueue(feed.discover, i),
                      onLongPress: () => showSongActionsSheet(context, ref, s),
                      child: SizedBox(
                        width: 156,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TrackCover(url: s.bestThumbnail, size: 156, radius: 14),
                            const SizedBox(height: 8),
                            Text(
                              s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF9CA3AF),
                                fontSize: 11.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],

          const SliverToBoxAdapter(child: SizedBox(height: 20)),
        ],
      ),
    );
  }

  Widget _buildSearchTab() {
    final history = ref.watch(libraryProvider).searchHistory;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
          child: TextField(
            controller: _searchCtrl,
            textInputAction: TextInputAction.search,
            onSubmitted: _performSearch,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Cari lagu, artis, atau album...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_searchCtrl.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {
                          _searchResults = [];
                          _searchError = null;
                        });
                      },
                    ),
                  IconButton(
                    tooltip: 'Cari',
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: () => _performSearch(_searchCtrl.text),
                  ),
                ],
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
          const LinearProgressIndicator(
            minHeight: 2,
            color: Color(0xFF7DD3FC),
          ),
        if (_searchError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
            child: Text(
              _searchError!,
              style: const TextStyle(color: Color(0xFF9CA3AF)),
            ),
          ),
        Expanded(
          child: _searchResults.isNotEmpty
              ? ListView.builder(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: _searchResults.length,
                  itemBuilder: (_, i) => _songTile(
                    _searchResults[i],
                    _searchResults,
                    i,
                    showDuration: true,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                  children: [
                    if (history.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text(
                          'Riwayat pencarian',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final q in history)
                            InputChip(
                              label: Text(q, style: const TextStyle(fontSize: 12.5)),
                              backgroundColor: const Color(0xFF171B24),
                              side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                              onPressed: () {
                                _searchCtrl.text = q;
                                _performSearch(q);
                              },
                              onDeleted: () => ref
                                  .read(libraryProvider.notifier)
                                  .removeSearchQuery(q),
                              deleteIconColor: Colors.white54,
                            ),
                        ],
                      ),
                      const SizedBox(height: 22),
                    ],
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Jelajah cepat',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 2.1,
                      ),
                      itemCount: _quickGenres.length,
                      itemBuilder: (_, i) {
                        final g = _quickGenres[i];
                        return Material(
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              _searchCtrl.text = g.title;
                              _performSearch(g.query);
                            },
                            child: Ink(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: g.colors,
                                ),
                              ),
                              padding: const EdgeInsets.all(14),
                              child: Align(
                                alignment: Alignment.bottomLeft,
                                child: Text(
                                  g.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.5,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildLibraryTab() {
    final lib = ref.watch(libraryProvider);
    final player = ref.read(playerProvider);
    const tabs = ['Favorit', 'Playlist', 'Riwayat', 'YT Music'];

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Koleksi Anda',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Equalizer',
                  icon: const Icon(Icons.tune_rounded, color: Colors.white70),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const EqualizerScreen()),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 46,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              itemCount: tabs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final selected = _libraryTab == i;
                return ChoiceChip(
                  label: Text(
                    tabs[i],
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                      color: selected ? const Color(0xFF090B0F) : Colors.white,
                    ),
                  ),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(99),
                  ),
                  onSelected: (_) => setState(() => _libraryTab = i),
                );
              },
            ),
          ),
        ),
        if (_libraryTab == 0) ..._buildFavoritesSlivers(lib.favorites, player),
        if (_libraryTab == 1) ..._buildPlaylistsSlivers(lib.playlists),
        if (_libraryTab == 2) ..._buildHistorySlivers(lib.history),
        if (_libraryTab == 3) ..._buildYtMusicSlivers(lib),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }

  List<Widget> _buildFavoritesSlivers(List<Song> favs, WhyPlayer player) {
    if (favs.isEmpty) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text(
              'Belum ada lagu favorit.\nTap ikon hati pada lagu yang kamu suka.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF9CA3AF)),
            ),
          ),
        ),
      ];
    }
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Row(
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF090B0F),
                ),
                onPressed: () {
                  player.openQueue(favs, startIndex: 0);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PlayerScreen()),
                  );
                },
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: const Text('Putar Semua', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white24),
                ),
                onPressed: () {
                  final shuffled = List<Song>.of(favs)..shuffle();
                  player.openQueue(shuffled, startIndex: 0);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PlayerScreen()),
                  );
                },
                icon: const Icon(Icons.shuffle_rounded, size: 18),
                label: const Text('Acak'),
              ),
            ],
          ),
        ),
      ),
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (_, i) => _songTile(favs[i], favs, i, showDuration: true),
          childCount: favs.length,
        ),
      ),
    ];
  }

  List<Widget> _buildPlaylistsSlivers(List<UserPlaylist> playlists) {
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF090B0F),
                ),
                onPressed: _createPlaylistDialog,
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('Buat Playlist', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white24),
                ),
                onPressed: _importingPlaylist ? null : _importPlaylistDialog,
                icon: _importingPlaylist
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(_importingPlaylist ? 'Mengimpor...' : 'Impor YouTube'),
              ),
            ],
          ),
        ),
      ),
      if (playlists.isEmpty)
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text(
              'Belum ada playlist.\nBuat playlist baru atau impor dari URL YouTube.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF9CA3AF)),
            ),
          ),
        )
      else
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) {
              final pl = playlists[i];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                leading: TrackCover(url: pl.bestCover, size: 52, radius: 10),
                title: Text(
                  pl.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${pl.songs.length} lagu',
                  style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.white54, size: 20),
                  onPressed: () => _confirmDeletePlaylist(pl),
                ),
                onTap: () => _openPlaylist(pl),
              );
            },
            childCount: playlists.length,
          ),
        ),
    ];
  }

  List<Widget> _buildHistorySlivers(List<Song> history) {
    if (history.isEmpty) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text(
              'Riwayat lagu yang diputar akan muncul di sini.',
              style: TextStyle(color: Color(0xFF9CA3AF)),
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.only(top: 10),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) => _songTile(history[i], history, i, showDuration: true),
            childCount: history.length,
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildYtMusicSlivers(LibraryState lib) {
    if (!lib.isYtConnected) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF13161D),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.cloud_sync_rounded, color: Color(0xFF7DD3FC), size: 32),
                  const SizedBox(height: 12),
                  const Text(
                    'Sinkronisasi YouTube Music',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Hubungkan akun untuk menampilkan rekomendasi personal, lagu disukai, riwayat, dan playlist YT Music kamu.',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF7DD3FC),
                      foregroundColor: const Color(0xFF090B0F),
                    ),
                    onPressed: _openYtLogin,
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Hubungkan Akun', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF13161D),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF34D399).withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Color(0xFF34D399), size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'YT Music terhubung',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                ),
                TextButton(
                  onPressed: lib.syncingAccount
                      ? null
                      : () => ref.read(libraryProvider.notifier).syncYtAccount(),
                  child: Text(lib.syncingAccount ? 'Sinkron...' : 'Sinkronkan'),
                ),
                TextButton(
                  onPressed: () async {
                    await ref.read(libraryProvider.notifier).disconnectYtAccount();
                    if (mounted) ref.read(homeFeedProvider.notifier).refresh();
                  },
                  child: const Text(
                    'Putus',
                    style: TextStyle(color: Color(0xFFFB7185)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      if (lib.syncingAccount)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: LinearProgressIndicator(minHeight: 2, color: Color(0xFF7DD3FC)),
          ),
        ),
      if (lib.ytLiked.isNotEmpty) ...[
        SliverToBoxAdapter(child: _sectionHeader('Disukai di YT Music')),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) => _songTile(lib.ytLiked[i], lib.ytLiked, i),
            childCount: lib.ytLiked.take(15).length,
          ),
        ),
      ],
      if (lib.ytPlaylists.isNotEmpty) ...[
        SliverToBoxAdapter(child: _sectionHeader('Playlist YT Music')),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) {
              final pl = lib.ytPlaylists[i];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
                leading: TrackCover(url: pl.bestCover, size: 48, radius: 9),
                title: Text(pl.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: const Text(
                  'Playlist akun YouTube Music',
                  style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white54),
                onTap: () => _openPlaylist(pl),
              );
            },
            childCount: lib.ytPlaylists.length,
          ),
        ),
      ],
      if (lib.ytHistory.isNotEmpty) ...[
        SliverToBoxAdapter(child: _sectionHeader('Riwayat YT Music')),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) => _songTile(lib.ytHistory[i], lib.ytHistory, i),
            childCount: lib.ytHistory.take(15).length,
          ),
        ),
      ],
      if (!lib.syncingAccount &&
          lib.ytLiked.isEmpty &&
          lib.ytPlaylists.isEmpty &&
          lib.ytHistory.isEmpty)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Belum ada data yang diterima dari YT Music. Coba tekan Sinkronkan atau login ulang.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF9CA3AF)),
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    return Scaffold(
      body: StreamBuilder<Song?>(
        stream: player.nowPlayingStream,
        initialData: player.currentSong,
        builder: (context, snap) {
          final current = snap.data ?? player.currentSong;
          return AmbientBackdrop(
            imageUrl: _tabIndex == 0 ? current?.bestThumbnail : null,
            intensity: 0.24,
            child: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: IndexedStack(
                      index: _tabIndex,
                      children: [
                        _buildHomeTab(),
                        _buildSearchTab(),
                        _buildLibraryTab(),
                      ],
                    ),
                  ),
                  const MiniPlayer(),
                ],
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF0E1015),
        indicatorColor: const Color(0xFF7DD3FC).withValues(alpha: 0.18),
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: Color(0xFF7DD3FC)),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            selectedIcon: Icon(Icons.search_rounded, color: Color(0xFF7DD3FC)),
            label: 'Cari',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music_rounded, color: Color(0xFF7DD3FC)),
            label: 'Koleksi',
          ),
        ],
      ),
    );
  }
}
