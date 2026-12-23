import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MpvAudioKit.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0E1015),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const ProviderScope(child: WhySoundApp()));
}

class WhySoundApp extends StatelessWidget {
  const WhySoundApp({super.key});

  @override
  Widget build(BuildContext context) {
    final baseText = GoogleFonts.plusJakartaSansTextTheme(
      ThemeData.dark().textTheme,
    );
    return MaterialApp(
      title: 'WhySound',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF090B0F),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFF3F4F6),
          onPrimary: Color(0xFF090B0F),
          secondary: Color(0xFF7DD3FC),
          surface: Color(0xFF13161D),
          surfaceContainerHighest: Color(0xFF1C202B),
        ),
        textTheme: baseText,
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: Color(0xFFF3F4F6),
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: const Color(0xFF1E222D),
          contentTextStyle: const TextStyle(color: Color(0xFFF3F4F6)),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        sliderTheme: const SliderThemeData(
          activeTrackColor: Color(0xFFF3F4F6),
          inactiveTrackColor: Color(0x33FFFFFF),
          thumbColor: Color(0xFFF3F4F6),
          overlayColor: Color(0x28FFFFFF),
          trackHeight: 3,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
