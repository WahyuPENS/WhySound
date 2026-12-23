import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/eq_preset.dart';
import '../providers/player_provider.dart';

class EqualizerScreen extends ConsumerStatefulWidget {
  const EqualizerScreen({super.key});

  @override
  ConsumerState<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends ConsumerState<EqualizerScreen> {
  Future<void> _save() => ref.read(playerProvider).saveEqToPrefs();

  Future<void> _applyPreset(EqPreset preset) async {
    final player = ref.read(playerProvider);
    await player.applyPreset(preset);
    await _save();
    if (mounted) setState(() {});
  }

  Future<void> _changeBand(int index, double value) async {
    final player = ref.read(playerProvider);
    await player.setEqBand(index, value);
    await _save();
    if (mounted) setState(() {});
  }

  Future<void> _changePreamp(double value) async {
    final player = ref.read(playerProvider);
    await player.setPreamp(value);
    await _save();
    if (mounted) setState(() {});
  }

  Future<void> _toggleEnabled(bool value) async {
    final player = ref.read(playerProvider);
    await player.setEqEnabled(value);
    await _save();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final bands = player.eqBands;

    return Scaffold(
      appBar: AppBar(title: const Text('Equalizer')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Equalizer'),
              subtitle: const Text('18-band audio equalizer'),
              value: player.eqEnabled,
              activeTrackColor: const Color(0xFF7DD3FC),
              onChanged: _toggleEnabled,
            ),
            const SizedBox(height: 12),
            const Text(
              'PRESET',
              style: TextStyle(
                color: Color(0xFF9CA3AF),
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in EqPreset.builtIns)
                  ChoiceChip(
                    label: Text(preset.name),
                    selected: preset.matches(bands, player.preamp),
                    onSelected: (_) => _applyPreset(preset),
                  ),
              ],
            ),
            const SizedBox(height: 26),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Preamp',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  '${player.preamp.toStringAsFixed(1)} dB',
                  style: const TextStyle(color: Color(0xFF9CA3AF)),
                ),
              ],
            ),
            Slider(
              value: player.preamp.clamp(-12.0, 12.0).toDouble(),
              min: -12,
              max: 12,
              divisions: 48,
              activeColor: const Color(0xFF7DD3FC),
              onChanged: _changePreamp,
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 224,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: EqPreset.bandLabels.length,
                itemBuilder: (context, index) => SizedBox(
                  width: 48,
                  child: Column(
                    children: [
                      Text(
                        '${bands[index].toStringAsFixed(1)}',
                        style: const TextStyle(
                          color: Color(0xFF9CA3AF),
                          fontSize: 10,
                        ),
                      ),
                      Expanded(
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: Slider(
                            value: bands[index].clamp(-12.0, 12.0).toDouble(),
                            min: -12,
                            max: 12,
                            divisions: 48,
                            activeColor: const Color(0xFF7DD3FC),
                            onChanged: (value) => _changeBand(index, value),
                          ),
                        ),
                      ),
                      Text(
                        EqPreset.bandLabels[index],
                        style: const TextStyle(
                          color: Color(0xFF9CA3AF),
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Frequency (Hz)',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF6B7280), fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}