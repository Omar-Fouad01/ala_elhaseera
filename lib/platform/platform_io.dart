import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';
import 'package:video_player/video_player.dart';

const bool kIsWebPlatform = false;

/// على الموبايل مفيش تجهيز مطلوب لمصنع قاعدة البيانات.
Future<void> platformInitDb() async {}

String _dir = '';

/// الملفات بتتخزن في مجلد media داخل مجلد التطبيق.
Future<void> blobInit() async {
  final base = await getApplicationDocumentsDirectory();
  final d = Directory(p.join(base.path, 'media'));
  if (!await d.exists()) await d.create(recursive: true);
  _dir = d.path;
}

Future<void> blobWrite(String name, Uint8List bytes, {DatabaseExecutor? ex}) async {
  await File(p.join(_dir, name)).writeAsBytes(bytes, flush: true);
}

Future<Uint8List?> blobRead(String name) async {
  final f = File(p.join(_dir, name));
  if (!await f.exists()) return null;
  return f.readAsBytes();
}

Future<bool> blobExists(String name) => File(p.join(_dir, name)).exists();

Future<void> blobDelete(String name, {DatabaseExecutor? ex}) async {
  try {
    final f = File(p.join(_dir, name));
    if (await f.exists()) await f.delete();
  } catch (_) {}
}

/// بايتات ملف اختاره المستخدم (من المسار على الموبايل).
Future<Uint8List> pickedBytes(PlatformFile f) async {
  if (f.bytes != null) return f.bytes!;
  return File(f.path!).readAsBytes();
}

/// تسليم ملف ZIP للمستخدم: مشاركة على الموبايل.
Future<void> deliverZip(String fileName, Uint8List bytes, String text) async {
  final tmp = await getTemporaryDirectory();
  final path = p.join(tmp.path, fileName);
  await File(path).writeAsBytes(bytes, flush: true);
  await Share.shareXFiles([XFile(path)], text: text);
}

Future<VideoPlayerController> platformVideoController(String name) async {
  return VideoPlayerController.file(File(p.join(_dir, name)));
}
