import 'dart:io';
import 'package:flutter/material.dart';
import '../rust_bridge.dart';

const List<String> kWallpaperPresets = [
  'none',
  'doodle',
  'indigo',
  'emerald',
  'amber',
  'rose',
];

String wallpaperLabelKey(String preset) {
  switch (preset) {
    case 'doodle':
      return 'wallpaperDoodle';
    case 'indigo':
      return 'wallpaperIndigo';
    case 'emerald':
      return 'wallpaperEmerald';
    case 'amber':
      return 'wallpaperAmber';
    case 'rose':
      return 'wallpaperRose';
    case 'none':
      return 'wallpaperNone';
    default:
      return 'wallpaperCustom';
  }
}

class ChatWallpaperBackground extends StatelessWidget {
  final String wallpaper;
  final Widget child;

  const ChatWallpaperBackground({
    super.key,
    required this.wallpaper,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (wallpaper.startsWith('media:')) {
      final filename = wallpaper.substring('media:'.length);
      final path = RustBridge.resolveMediaFile(filename);
      if (path != null && File(path).existsSync()) {
        return Container(
          decoration: BoxDecoration(
            image: DecorationImage(
              image: FileImage(File(path)),
              fit: BoxFit.cover,
              colorFilter: ColorFilter.mode(
                isDark
                    ? Colors.black.withValues(alpha: 0.58)
                    : Colors.white.withValues(alpha: 0.62),
                BlendMode.srcOver,
              ),
            ),
          ),
          child: child,
        );
      }
    }

    if (wallpaper == 'doodle') {
      return CustomPaint(
        painter: _DoodlePainter(isDark: isDark),
        child: child,
      );
    }

    final colors = switch (wallpaper) {
      'indigo' => isDark
          ? [const Color(0xFF1E1B4B), const Color(0xFF0F172A)]
          : [const Color(0xFFE0E7FF), const Color(0xFFF5F7FF)],
      'emerald' => isDark
          ? [const Color(0xFF064E3B), const Color(0xFF09090B)]
          : [const Color(0xFFD1FAE5), const Color(0xFFF0FDF4)],
      'amber' => isDark
          ? [const Color(0xFF451A03), const Color(0xFF09090B)]
          : [const Color(0xFFFEF3C7), const Color(0xFFFFFBEB)],
      'rose' => isDark
          ? [const Color(0xFF4C0519), const Color(0xFF09090B)]
          : [const Color(0xFFFFE4E6), const Color(0xFFFFF1F2)],
      _ => null,
    };

    if (colors == null) return child;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: child,
    );
  }
}

class _DoodlePainter extends CustomPainter {
  final bool isDark;
  _DoodlePainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final p1 = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06);
    final p2 = Paint()
      ..color = const Color(0xFF6366F1).withValues(alpha: isDark ? 0.10 : 0.08);
    const step = 26.0;
    for (double y = 10; y < size.height; y += step) {
      for (double x = 10; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.4, p1);
        canvas.drawCircle(Offset(x + step / 2, y + step / 2), 1.2, p2);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DoodlePainter old) => old.isDark != isDark;
}
