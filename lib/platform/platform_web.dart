import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:video_player/video_player.dart';
import 'package:web/web.dart' as web;

import '../data/db.dart';

const bool kIsWebPlatform = true;

/// SQLite على الويب (WebAssembly) والبيانات بتتحفظ في IndexedDB داخل المتصفح.
Future<void> platformInitDb() async {
  databaseFactory = databaseFactoryFfiWebNoWebWorker;
}

/// الوسائط على الويب بتتخزن كـ BLOB في جدول جوه نفس قاعدة البيانات.
Future<void> blobInit() async {
  await AppDb.db.execute(
      'CREATE TABLE IF NOT EXISTS media_blobs(name TEXT PRIMARY KEY, data BLOB NOT NULL)');
}

Future<void> blobWrite(String name, Uint8List bytes, {DatabaseExecutor? ex}) async {
  await (ex ?? AppDb.db).insert('media_blobs', {'name': name, 'data': bytes},
      conflictAlgorithm: ConflictAlgorithm.replace);
}

Future<Uint8List?> blobRead(String name) async {
  final r = await AppDb.db.query('media_blobs', where: 'name = ?', whereArgs: [name]);
  if (r.isEmpty) return null;
  final d = r.first['data'];
  if (d is Uint8List) return d;
  if (d is List) return Uint8List.fromList(d.cast<int>());
  return null;
}

Future<bool> blobExists(String name) async {
  final r = await AppDb.db.query('media_blobs',
      columns: ['name'], where: 'name = ?', whereArgs: [name], limit: 1);
  return r.isNotEmpty;
}

Future<void> blobDelete(String name, {DatabaseExecutor? ex}) async {
  try {
    await (ex ?? AppDb.db).delete('media_blobs', where: 'name = ?', whereArgs: [name]);
  } catch (_) {}
}

/// على الويب file_picker بيرجّع البايتات مباشرة.
Future<Uint8List> pickedBytes(PlatformFile f) async => f.bytes!;

String _mime(String name) {
  final e = name.toLowerCase();
  if (e.endsWith('.mp4') || e.endsWith('.m4v')) return 'video/mp4';
  if (e.endsWith('.webm')) return 'video/webm';
  if (e.endsWith('.mov')) return 'video/quicktime';
  return 'application/octet-stream';
}

/// تسليم ملف ZIP: تحميل عادي من المتصفح.
Future<void> deliverZip(String fileName, Uint8List bytes, String text) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'application/zip'));
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName;
  web.document.body?.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
}

Future<VideoPlayerController> platformVideoController(String name) async {
  final bytes = await blobRead(name);
  if (bytes == null) throw StateError('missing');
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: _mime(name)));
  return VideoPlayerController.networkUrl(Uri.parse(web.URL.createObjectURL(blob)));
}
