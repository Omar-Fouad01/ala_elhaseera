import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/media_store.dart';
import '../data/models.dart';
import 'category_icons.dart';

/// صورة الفقرة بحجم ثابت. لو مفيش صورة تظهر أيقونة الفقرة.
class SectionImage extends StatelessWidget {
  final String? mediaId;
  final String? iconKey;
  final double size;
  final double radius;
  const SectionImage({
    super.key,
    required this.mediaId,
    required this.size,
    this.iconKey,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withAlpha(30),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(iconFor(iconKey), size: size * 0.5, color: Theme.of(context).colorScheme.primary),
    );
    if (mediaId == null) return fallback;
    return FutureBuilder<MediaAsset?>(
      future: MediaStore.get(mediaId),
      builder: (context, snap) {
        final a = snap.data;
        if (a == null || a.type != 'image') return fallback;
        return FutureBuilder<Uint8List?>(
          future: MediaStore.bytes(a),
          builder: (context, bs) {
            final b = bs.data;
            if (b == null) return fallback;
            return ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Image.memory(b, width: size, height: size, fit: BoxFit.cover),
            );
          },
        );
      },
    );
  }
}

/// صورة الفقرة بتملا المساحة المتاحة (للوحة الأسئلة).
class SectionPicture extends StatelessWidget {
  final String? mediaId;
  final String? iconKey;
  final double radius;
  const SectionPicture({super.key, required this.mediaId, this.iconKey, this.radius = 14});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        color: cs.primary.withAlpha(30),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(child: Icon(iconFor(iconKey), size: 44, color: cs.primary)),
    );
    if (mediaId == null) return placeholder;
    return FutureBuilder<MediaAsset?>(
      future: MediaStore.get(mediaId),
      builder: (context, snap) {
        final a = snap.data;
        if (a == null || a.type != 'image') return placeholder;
        return FutureBuilder<Uint8List?>(
          future: MediaStore.bytes(a),
          builder: (context, bs) {
            final b = bs.data;
            if (b == null) return placeholder;
            return ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Image.memory(b, fit: BoxFit.cover, width: double.infinity, height: double.infinity),
            );
          },
        );
      },
    );
  }
}
