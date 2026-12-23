import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song.dart';
import '../models/playlist_model.dart';
import '../models/eq_preset.dart';

class StorageService {
  static const _kEqBands = 'eq_bands';
  static const _kEqPreamp = 'eq_preamp';
  static const _kEqEnabled = 'eq_enabled';
  static const _kFavorites = 'favorites';
  static const _kCustomPresets = 'custom_presets';
  static const _kHistory = 'play_history';
  static const _kPlaylists = 'user_playlists';
  static const _kSearchHistory = 'search_history';
  static const _kYtCookie = 'ytm_cookie_raw';
  static const _kAutoRadio = 'auto_radio_enabled';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<void> saveEq({
    required List<double> bands,
    required double preamp,
    required bool enabled,
  }) async {
    final p = await _prefs;
    await p.setString(_kEqBands, jsonEncode(bands));
    await p.setDouble(_kEqPreamp, preamp);
    await p.setBool(_kEqEnabled, enabled);
  }

  Future<({List<double> bands, double preamp, bool enabled})> loadEq() async {
    final p = await _prefs;
    final bandsRaw = p.getString(_kEqBands);
    var bands = bandsRaw != null
        ? (jsonDecode(bandsRaw) as List)
            .map((e) => (e as num).toDouble())
            .toList()
        : EqPreset.flat();
    if (bands.length != 18) bands = EqPreset.flat();
    return (
      bands: bands,
      preamp: p.getDouble(_kEqPreamp) ?? 0.0,
      enabled: p.getBool(_kEqEnabled) ?? true,
    );
  }

  Future<void> saveFavorites(List<Song> songs) async {
    final p = await _prefs;
    await p.setString(
      _kFavorites,
      jsonEncode(songs.map((s) => s.toJson()).toList()),
    );
  }

  Future<List<Song>> loadFavorites() async {
    final p = await _prefs;
    final raw = p.getString(_kFavorites);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Song.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<Song> songs) async {
    final p = await _prefs;
    await p.setString(
      _kHistory,
      jsonEncode(songs.take(40).map((s) => s.toJson()).toList()),
    );
  }

  Future<List<Song>> loadHistory() async {
    final p = await _prefs;
    final raw = p.getString(_kHistory);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Song.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> savePlaylists(List<UserPlaylist> lists) async {
    final p = await _prefs;
    await p.setString(
      _kPlaylists,
      jsonEncode(lists.map((e) => e.toJson()).toList()),
    );
  }

  Future<List<UserPlaylist>> loadPlaylists() async {
    final p = await _prefs;
    final raw = p.getString(_kPlaylists);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => UserPlaylist.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveSearchHistory(List<String> queries) async {
    final p = await _prefs;
    await p.setStringList(_kSearchHistory, queries.take(12).toList());
  }

  Future<List<String>> loadSearchHistory() async {
    final p = await _prefs;
    return p.getStringList(_kSearchHistory) ?? [];
  }

  Future<void> saveYtCookie(String cookie) async {
    final p = await _prefs;
    if (cookie.trim().isEmpty) {
      await p.remove(_kYtCookie);
    } else {
      await p.setString(_kYtCookie, cookie.trim());
    }
  }

  Future<String> loadYtCookie() async {
    final p = await _prefs;
    return p.getString(_kYtCookie) ?? '';
  }

  Future<void> saveAutoRadio(bool enabled) async {
    final p = await _prefs;
    await p.setBool(_kAutoRadio, enabled);
  }

  Future<bool> loadAutoRadio() async {
    final p = await _prefs;
    return p.getBool(_kAutoRadio) ?? true;
  }

  Future<void> saveCustomPresets(List<EqPreset> presets) async {
    final p = await _prefs;
    await p.setString(
      _kCustomPresets,
      jsonEncode(presets
          .map((e) => {'name': e.name, 'gains': e.gains, 'preamp': e.preamp})
          .toList()),
    );
  }

  Future<List<EqPreset>> loadCustomPresets() async {
    final p = await _prefs;
    final raw = p.getString(_kCustomPresets);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) {
        final map = e as Map;
        var gains = (map['gains'] as List)
            .map((v) => (v as num).toDouble())
            .toList();
        if (gains.length != 18) gains = EqPreset.flat();
        return EqPreset(
          name: map['name'] as String,
          gains: gains,
          preamp: (map['preamp'] as num?)?.toDouble() ?? 0.0,
          isCustom: true,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }
}
