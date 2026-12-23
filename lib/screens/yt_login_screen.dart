import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../providers/library_provider.dart';
import '../services/innertube_service.dart';

class YtLoginScreen extends ConsumerStatefulWidget {
  const YtLoginScreen({super.key});

  @override
  ConsumerState<YtLoginScreen> createState() => _YtLoginScreenState();
}

class _YtLoginScreenState extends ConsumerState<YtLoginScreen> {
  static const _cookieChannel = MethodChannel('com.whysound/cookies');
  late final WebViewController _ctrl;
  int _progress = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onPageFinished: (url) {
            if (url.contains('music.youtube.com')) {
              _tryAutoCapture();
            }
          },
        ),
      )
      ..loadRequest(
        Uri.parse(
          'https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fmusic.youtube.com%2F',
        ),
      );
  }

  Future<String> _readCombinedCookies() async {
    final c1 = (await _cookieChannel.invokeMethod<String>(
            'getCookies', {'url': 'https://music.youtube.com'})) ??
        '';
    final c2 = (await _cookieChannel.invokeMethod<String>(
            'getCookies', {'url': 'https://www.youtube.com'})) ??
        '';
    final map = <String, String>{};
    for (final raw in [c2, c1]) {
      for (final pair in raw.split(';')) {
        final idx = pair.indexOf('=');
        if (idx > 0) {
          final k = pair.substring(0, idx).trim();
          final v = pair.substring(idx + 1).trim();
          if (k.isNotEmpty && v.isNotEmpty) map[k] = v;
        }
      }
    }
    return map.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  Future<void> _tryAutoCapture() async {
    if (_saving) return;
    final cookie = await _readCombinedCookies();
    if (InnerTubeService.extractSapisid(cookie) != null) {
      await _saveAndClose(cookie);
    }
  }

  Future<void> _manualSave() async {
    if (_saving) return;
    final cookie = await _readCombinedCookies();
    if (InnerTubeService.extractSapisid(cookie) == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selesaikan login akun Google dulu hingga beranda YT Music muncul.'),
          ),
        );
      }
      return;
    }
    await _saveAndClose(cookie);
  }

  Future<void> _saveAndClose(String cookie) async {
    _saving = true;
    await ref.read(libraryProvider.notifier).saveYtCookie(cookie);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Akun YouTube Music tersinkronisasi')),
      );
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090B0F),
      appBar: AppBar(
        backgroundColor: const Color(0xFF13161D),
        title: const Text('Hubungkan YouTube Music', style: TextStyle(fontSize: 15.5)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton(
              onPressed: _manualSave,
              child: const Text(
                'Selesai',
                style: TextStyle(color: Color(0xFF7DD3FC), fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_progress < 100)
            LinearProgressIndicator(
              value: _progress / 100,
              minHeight: 2,
              color: const Color(0xFF7DD3FC),
            ),
          Expanded(child: WebViewWidget(controller: _ctrl)),
        ],
      ),
    );
  }
}
