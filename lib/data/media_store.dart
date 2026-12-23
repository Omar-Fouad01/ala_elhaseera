import 'dart:collection';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/util.dart';
import '../platform/platform.dart';
import 'db.dart';
import 'models.dart';

/// تخزين ملفات الوسائط (صور/صوت/فيديو). على الموبايل ملفات في مجلد التطبيق،
/// وعلى الويب BLOB في قاعدة البيانات. الجدول يحتفظ بمرجع فقط.
class MediaStore {
  static final Map<String, MediaAsset> _cache = {};
  static final LinkedHashMap<String, Uint8List> _bytes = LinkedHashMap();

  static Future<void> init() => blobInit();

  static String typeForExtension(String ext) {
    final e = ext.toLowerCase().replaceAll('.', '');
    const img = ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'];
    const aud = ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus', 'flac'];
    const vid = ['mp4', 'm4v', 'mov', 'webm', '3gp', 'mkv'];
    if (img.contains(e)) return 'image';
    if (aud.contains(e)) return 'audio';
    if (vid.contains(e)) return 'video';
    return 'unknown';
  }

  static Future<MediaAsset> importBytes(List<int> bytes, String type, String ext,
      {String? name, DatabaseExecutor? ex}) async {
    final id = newId();
    final fileName = '$id$ext';
    await blobWrite(fileName, Uint8List.fromList(bytes), ex: ex);
    return _register(id, type, fileName, name, ex);
  }

  static Future<MediaAsset> _register(
      String id, String type, String fileName, String? name, DatabaseExecutor? ex) async {
    final a = MediaAsset(
      id: id,
      type: type,
      path: fileName,
      name: name,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    await (ex ?? AppDb.db).insert('media_assets', a.toMap());
    _cache[id] = a;
    return a;
  }

  static Future<MediaAsset?> get(String? id) async {
    if (id == null) return null;
    final c = _cache[id];
    if (c != null) return c;
    final r = await AppDb.db.query('media_assets', where: 'id = ?', whereArgs: [id]);
    if (r.isEmpty) return null;
    final a = MediaAsset.fromMap(r.first);
    _cache[id] = a;
    return a;
  }

  /// بايتات الملف (مع كاش صغير عشان الصور ما تتقراش كل مرة).
  static Future<Uint8List?> bytes(MediaAsset a) async {
    final c = _bytes.remove(a.path);
    if (c != null) {
      _bytes[a.path] = c;
      return c;
    }
    final b = await blobRead(a.path);
    if (b == null) return null;
    _bytes[a.path] = b;
    while (_bytes.length > 30) {
      _bytes.remove(_bytes.keys.first);
    }
    return b;
  }

  static Future<bool> exists(MediaAsset a) => blobExists(a.path);

  static String extOf(MediaAsset a) => p.extension(a.path);

  static Future<void> delete(String? id, {DatabaseExecutor? ex}) async {
    if (id == null) return;
    final a = await get(id);
    await (ex ?? AppDb.db).delete('media_assets', where: 'id = ?', whereArgs: [id]);
    _cache.remove(id);
    if (a != null) {
      _bytes.remove(a.path);
      await blobDelete(a.path, ex: ex);
    }
  }
}
