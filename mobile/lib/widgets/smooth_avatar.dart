import 'dart:io';
import 'package:flutter/material.dart';
import '../rust_bridge.dart';

Color parseHexColor(String hex) {
  final clean = hex.replaceFirst('#', '');
  if (clean.length == 6) {
    return Color(int.parse('FF$clean', radix: 16));
  }
  return const Color(0xFF6366F1);
}

class SmoothAvatar extends StatelessWidget {
  final String name;
  final String? avatarPath;
  final String colorHex;
  final double radius;

  const SmoothAvatar({
    super.key,
    required this.name,
    this.avatarPath,
    this.colorHex = '#6366F1',
    this.radius = 22,
  });

  @override
  Widget build(BuildContext context) {
    final fullPath = RustBridge.resolveMediaFile(avatarPath);
    if (fullPath != null && File(fullPath).existsSync()) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: FileImage(File(fullPath)),
      );
    }

    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2);
    final initials = parts.map((p) => p[0].toUpperCase()).join();

    return CircleAvatar(
      radius: radius,
      backgroundColor: parseHexColor(colorHex),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: radius * 0.72,
        ),
      ),
    );
  }
}

Future<void> showAvatarLightbox(
  BuildContext context, {
  required String name,
  String? avatarPath,
  String colorHex = '#6366F1',
}) {
  final fullPath = RustBridge.resolveMediaFile(avatarPath);
  final hasImage = fullPath != null && File(fullPath).existsSync();
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: hasImage
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.file(
                          File(fullPath),
                          fit: BoxFit.contain,
                        ),
                      )
                    : SmoothAvatar(
                        name: name,
                        avatarPath: avatarPath,
                        colorHex: colorHex,
                        radius: 96,
                      ),
              ),
              const SizedBox(height: 16),
              Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close, color: Colors.white),
            ),
          ),
        ],
      ),
    ),
  );
}
