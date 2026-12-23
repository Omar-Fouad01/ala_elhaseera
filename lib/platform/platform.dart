/// طبقة الفروق بين الموبايل (dart:io) والويب. باقي الكود بيستدعي الدوال دي بس.
export 'platform_io.dart' if (dart.library.js_interop) 'platform_web.dart';
