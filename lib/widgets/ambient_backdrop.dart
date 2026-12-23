import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Latar belakang atmosferik berbasis blur cover art (ringan di GPU).
class AmbientBackdrop extends StatelessWidget {
  final String? imageUrl;
  final double intensity;
  final Widget child;

  const AmbientBackdrop({
    super.key,
    required this.imageUrl,
    this.intensity = 0.42,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final hasImg = imageUrl != null && imageUrl!.isNotEmpty;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF090B0F)),
        if (hasImg)
          Positioned.fill(
            child: Opacity(
              opacity: intensity,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 52, sigmaY: 52),
                child: CachedNetworkImage(
                  imageUrl: imageUrl!,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          )
        else
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.4, -0.7),
                  radius: 1.25,
                  colors: [
                    const Color(0xFF1D3557).withValues(alpha: 0.42),
                    const Color(0xFF141824).withValues(alpha: 0.2),
                    const Color(0xFF090B0F),
                  ],
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.45, 1.0],
                colors: [
                  const Color(0xFF090B0F).withValues(alpha: 0.35),
                  const Color(0xFF090B0F).withValues(alpha: 0.78),
                  const Color(0xFF090B0F),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
