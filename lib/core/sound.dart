import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

import '../data/db.dart';
import '../data/media_store.dart';
import '../data/models.dart';

/// المؤثرات الصوتية العامة (اختيارية). لو مفيش ملف معيّن لحدث، مفيش صوت.
class Sound {
  static const Map<String, String> events = {
    'correct': 'إجابة صحيحة',
    'wrong': 'إجابة خاطئة',
    'timer_start': 'بدء الوقت',
    'timer_end': 'انتهاء الوقت',
    'transition': 'الانتقال بين الألعاب',
    'winner': 'إعلان الفائز',
  };

  static final Map<String, Uint8List> _bytes = {};
  static final Map<String, String> _ext = {};
  static AudioPlayer? _player;

  static Future<void> refresh() async {
    _bytes.clear();
    _ext.clear();
    final rows = await AppDb.db.query('sound_effects', where: 'enabled = 1');
    for (final r in rows) {
      final a = await MediaStore.get(r['media_id'] as String?);
      if (a == null) continue;
      final b = await MediaStore.bytes(a);
      if (b != null) {
        _bytes[r['event_key'] as String] = b;
        _ext[r['event_key'] as String] = MediaStore.extOf(a);
      }
    }
  }

  static Future<void> play(String event) async {
    final b = _bytes[event];
    if (b == null) return;
    try {
      _player ??= AudioPlayer();
      await _player!.stop();
      await _player!.play(BytesSource(b, mimeType: audioMime(_ext[event] ?? '')));
    } catch (_) {
      // الصوت اختياري: أي خطأ لا يوقف اللعب.
    }
  }
}

/// نوع MIME للصوت من الامتداد (مهم على الويب).
String? audioMime(String ext) {
  switch (ext.toLowerCase().replaceAll('.', '')) {
    case 'mp3':
      return 'audio/mpeg';
    case 'wav':
      return 'audio/wav';
    case 'm4a':
      return 'audio/mp4';
    case 'aac':
      return 'audio/aac';
    case 'ogg':
    case 'opus':
      return 'audio/ogg';
    case 'flac':
      return 'audio/flac';
  }
  return null;
}
