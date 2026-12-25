import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/eq_preset.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';

class EqualizerScreen extends ConsumerStatefulWidget {
  const EqualizerScreen({super.key});

  @override
  ConsumerState<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends ConsumerState<EqualizerScreen> {
  List<EqPreset> _customPresets = [];
  bool _loadingPresets = true;

  @override
  void initState() {
    super.initState();
    _loadCustomPresets();
  }

  Future<void> _loadCustomPresets() async {
    final loaded = await ref.read(storageProvider).loadCustomPresets();
    if (mounted) {
      setState(() {
        _customPresets = loaded;
        _loadingPresets = false;
      });
    }
  }

  Future<void> _persistEq() => ref.read(playerProvider).saveEqToPrefs();

  Future<void> _applyPreset(EqPreset preset) async {
    final player = ref.read(playerProvider);
    await player.applyPreset(preset);
    await _persistEq();
    if (mounted) setState(() {});
  }

  Future<void> _resetFlat() async {
    await _applyPreset(EqPreset.builtIns.first);
  }

  Future<void> _toggleEnabled(bool enabled) async {
    final player = ref.read(playerProvider);
    await player.setEqEnabled(enabled);
    await _persistEq();
    if (mounted) setState(() {});
  }

  Future<void> _saveCustomPresetDialog() async {
    final player = ref.read(playerProvider);
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151821),
        title: const Text('Simpan Preset Kustom'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 28,
          decoration: const InputDecoration(
            hintText: 'Contoh: IEM Malam',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF7DD3FC),
              foregroundColor: const Color(0xFF090B0F),
            ),
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (name == null || name.isEmpty) return;
    final newPreset = EqPreset(
      name: name,
      gains: List<double>.of(player.eqBands),
      preamp: player.preamp,
      isCustom: true,
    );
    final updated = [
      newPreset,
      ..._customPresets.where(
        (p) => p.name.toLowerCase() != name.toLowerCase(),
      ),
    ];
    setState(() => _customPresets = updated);
    await ref.read(storageProvider).saveCustomPresets(updated);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Preset "$name" disimpan')),
      );
    }
  }

  Future<void> _deleteCustomPreset(EqPreset preset) async {
    final updated = _customPresets.where((p) => p.name != preset.name).toList();
    setState(() => _customPresets = updated);
    await ref.read(storageProvider).saveCustomPresets(updated);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Preset "${preset.name}" dihapus')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final bands = player.eqBands;
    final preamp = player.preamp;
    final enabled = player.eqEnabled;
    final allPresets = [...EqPreset.builtIns, ..._customPresets];

    return Scaffold(
      backgroundColor: const Color(0xFF090B0F),
      appBar: AppBar(
        title: const Text(
          'Equalizer 18-Band',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: _resetFlat,
            child: const Text(
              'Reset',
              style: TextStyle(color: Color(0xFF7DD3FC)),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
          children: [
            // Master toggle card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF13161D),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Superequalizer Aktif',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                ),
                subtitle: const Text(
                  '65 Hz – 20 kHz • Preamp & kurva real-time',
                  style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                ),
                value: enabled,
                activeThumbColor: const Color(0xFF090B0F),
                activeTrackColor: const Color(0xFF7DD3FC),
                onChanged: _toggleEnabled,
              ),
            ),
            const SizedBox(height: 16),

            // Real-time Bezier frequency response curve
            Container(
              height: 170,
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
              decoration: BoxDecoration(
                color: const Color(0xFF13161D),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _EqCurvePainter(
                        bands: bands,
                        enabled: enabled,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('65 Hz', style: TextStyle(color: Color(0xFF6B7280), fontSize: 10)),
                      Text('262 Hz', style: TextStyle(color: Color(0xFF6B7280), fontSize: 10)),
                      Text('1 kHz', style: TextStyle(color: Color(0xFF6B7280), fontSize: 10)),
                      Text('4.2 kHz', style: TextStyle(color: Color(0xFF6B7280), fontSize: 10)),
                      Text('20 kHz', style: TextStyle(color: Color(0xFF6B7280), fontSize: 10)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Presets header + Save button
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'PRESET',
                    style: TextStyle(
                      color: Color(0xFF9CA3AF),
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _saveCustomPresetDialog,
                  icon: const Icon(Icons.add_rounded, size: 17, color: Color(0xFF7DD3FC)),
                  label: const Text(
                    'Simpan Preset',
                    style: TextStyle(color: Color(0xFF7DD3FC), fontSize: 12.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (_loadingPresets)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(color: Color(0xFF7DD3FC)),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in allPresets)
                    InputChip(
                      label: Text(
                        preset.name,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: preset.matches(bands, preamp)
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      selected: preset.matches(bands, preamp),
                      selectedColor: const Color(0xFF7DD3FC).withValues(alpha: 0.22),
                      backgroundColor: const Color(0xFF13161D),
                      side: BorderSide(
                        color: preset.matches(bands, preamp)
                            ? const Color(0xFF7DD3FC)
                            : Colors.white.withValues(alpha: 0.08),
                      ),
                      onPressed: () => _applyPreset(preset),
                      onDeleted: preset.isCustom
                          ? () => _deleteCustomPreset(preset)
                          : null,
                      deleteIconColor: Colors.white54,
                    ),
                ],
              ),
            const SizedBox(height: 22),

            // Preamp card
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              decoration: BoxDecoration(
                color: const Color(0xFF13161D),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Preamp Gain',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                      ),
                      Text(
                        '${preamp >= 0 ? '+' : ''}${preamp.toStringAsFixed(1)} dB',
                        style: const TextStyle(
                          color: Color(0xFF7DD3FC),
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: preamp.clamp(-12.0, 12.0).toDouble(),
                    min: -12,
                    max: 12,
                    divisions: 48,
                    activeColor: enabled ? const Color(0xFF7DD3FC) : Colors.white30,
                    onChanged: (v) async {
                      await player.setPreamp(v);
                      if (mounted) setState(() {});
                    },
                    onChangeEnd: (_) => _persistEq(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 18-band vertical sliders
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF13161D),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: 248,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: EqPreset.bandLabels.length,
                      itemBuilder: (context, i) {
                        final val = bands[i].clamp(-12.0, 12.0).toDouble();
                        return SizedBox(
                          width: 48,
                          child: Column(
                            children: [
                              Text(
                                '${val >= 0 ? '+' : ''}${val.toStringAsFixed(1)}',
                                style: TextStyle(
                                  color: val.abs() > 0.05 && enabled
                                      ? const Color(0xFF7DD3FC)
                                      : const Color(0xFF9CA3AF),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Expanded(
                                child: RotatedBox(
                                  quarterTurns: 3,
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 3,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 6,
                                      ),
                                    ),
                                    child: Slider(
                                      value: val,
                                      min: -12,
                                      max: 12,
                                      divisions: 48,
                                      activeColor: enabled
                                          ? const Color(0xFF7DD3FC)
                                          : Colors.white24,
                                      inactiveColor: Colors.white12,
                                      thumbColor: enabled
                                          ? Colors.white
                                          : Colors.white38,
                                      onChanged: (v) async {
                                        await player.setEqBand(i, v);
                                        if (mounted) setState(() {});
                                      },
                                      onChangeEnd: (_) => _persistEq(),
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                EqPreset.bandLabels[i],
                                style: const TextStyle(
                                  color: Color(0xFF9CA3AF),
                                  fontSize: 9.5,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Geser horizontal untuk melihat semua 18 band (Hz)',
                    style: TextStyle(color: Color(0xFF6B7280), fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EqCurvePainter extends CustomPainter {
  final List<double> bands;
  final bool enabled;

  _EqCurvePainter({required this.bands, required this.enabled});

  @override
  void paint(Canvas canvas, Size size) {
    if (bands.isEmpty) return;

    const minDb = -12.0;
    const maxDb = 12.0;
    final leftPad = 32.0;
    final drawWidth = size.width - leftPad;
    final height = size.height;

    // Horizontal grid lines (-12, 0, +12 dB)
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    final zeroPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..strokeWidth = 1;

    final labelStyle = const TextStyle(
      color: Color(0xFF6B7280),
      fontSize: 9.5,
    );

    for (final db in [12, 0, -12]) {
      final y = ((maxDb - db) / (maxDb - minDb)) * height;
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width, y),
        db == 0 ? zeroPaint : gridPaint,
      );
      final tp = TextPainter(
        text: TextSpan(text: '${db > 0 ? '+$db' : '$db'}', style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, (y - tp.height / 2).clamp(0.0, height - tp.height)));
    }

    final points = <Offset>[];
    final stepX = bands.length > 1 ? drawWidth / (bands.length - 1) : drawWidth;
    for (var i = 0; i < bands.length; i++) {
      final v = enabled ? bands[i].clamp(minDb, maxDb) : 0.0;
      final x = leftPad + stepX * i;
      final y = ((maxDb - v) / (maxDb - minDb)) * height;
      points.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final accent = enabled ? const Color(0xFF7DD3FC) : const Color(0xFF6B7280);
    final fillPath = Path.from(linePath)
      ..lineTo(points.last.dx, height)
      ..lineTo(points.first.dx, height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accent.withValues(alpha: enabled ? 0.30 : 0.12),
          accent.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(leftPad, 0, drawWidth, height));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = accent
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, strokePaint);

    final dotPaint = Paint()..color = enabled ? Colors.white : accent;
    for (final p in points) {
      canvas.drawCircle(p, 2.3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _EqCurvePainter oldDelegate) {
    if (oldDelegate.enabled != enabled || oldDelegate.bands.length != bands.length) {
      return true;
    }
    for (var i = 0; i < bands.length; i++) {
      if ((oldDelegate.bands[i] - bands[i]).abs() > 0.01) return true;
    }
    return false;
  }
}
