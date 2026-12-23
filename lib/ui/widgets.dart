import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../app.dart' show themeController;
import '../core/sound.dart' show audioMime;
import '../core/tokens.dart';
import '../data/media_store.dart';
import '../data/models.dart';
import '../platform/platform.dart' show platformVideoController;

// ───────── حوارات ─────────

Future<bool> confirmDialog(BuildContext context, String message,
    {String ok = 'تأكيد', String cancel = 'إلغاء'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(message, style: const TextStyle(fontSize: 18)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(cancel)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

Future<void> infoDialog(BuildContext context, String title, String message) {
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(message)),
      actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('تمام'))],
    ),
  );
}

/// اختيار فريق بالأسماء الفعلية. يرجع 0 أو 1، أو -1 لو اختار [extraLabel]، أو null عند الإلغاء.
Future<int?> pickTeamDialog(BuildContext context, List<String> names,
    {String title = 'اختار الفريق', String? extraLabel, String cancelLabel = 'إلغاء'}) {
  return showDialog<int>(
    context: context,
    builder: (c) {
      final t = c.tk;
      return AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 2; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SizedBox(
                  width: 280,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: t.team(i)),
                    onPressed: () => Navigator.pop(c, i),
                    child: Text(names[i]),
                  ),
                ),
              ),
            if (extraLabel != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SizedBox(
                  width: 280,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(c, -1),
                    child: Text(extraLabel),
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(cancelLabel)),
        ],
      );
    },
  );
}

// ───────── لوحات النقاط ─────────

/// شريط نقاط بدون أزرار (عرض فقط).
class ScoreBar extends StatelessWidget {
  final List<String> names;
  final List<int> scores;
  final int? active;
  const ScoreBar({super.key, required this.names, required this.scores, this.active});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Row(
      children: [
        for (var i = 0; i < 2; i++) ...[
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(1),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
              decoration: BoxDecoration(
                color: tint(t.team(i), 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: active == i ? t.gold : t.team(i), width: active == i ? 3.5 : 1.5),
              ),
              child: Row(
                children: [
                  if (active == i) Icon(Icons.star, color: t.gold, size: 20),
                  Expanded(
                    child: Text(names[i],
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w800, color: t.team(i))),
                  ),
                  Text('${scores[i]}',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w900, color: t.team(i))),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// لوحة نقاط يدوية مدمجة (+/-) لكل فريق بالاسم الفعلي.
class ScorePanel extends StatelessWidget {
  final List<String> names;
  final List<int> scores;
  final void Function(int team, int delta) onAdjust;
  final int step;
  final int? active;
  const ScorePanel({
    super.key,
    required this.names,
    required this.scores,
    required this.onAdjust,
    this.step = 1,
    this.active,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Row(
      children: [
        for (var i = 0; i < 2; i++)
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(3),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: active == i ? t.gold : t.team(i), width: active == i ? 3.5 : 2),
              ),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onAdjust(i, -step),
                    icon: const Icon(Icons.remove),
                    tooltip: 'نقص',
                  ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(names[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontWeight: FontWeight.w800, color: t.team(i), fontSize: 14)),
                        Text('${scores[i]}',
                            style: TextStyle(
                                fontSize: 22, fontWeight: FontWeight.w900, color: t.team(i))),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onAdjust(i, step),
                    style: IconButton.styleFrom(backgroundColor: t.team(i)),
                    icon: const Icon(Icons.add),
                    tooltip: 'زيادة',
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ───────── عناصر عامة ─────────

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? border;
  final Color? fill;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.border,
    this.fill,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill ?? t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border ?? tint(t.text, 0.12), width: border == null ? 1 : 2),
      ),
      child: child,
    );
  }
}

class StatusChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  const StatusChip({super.key, required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tint(color, 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) Icon(icon, size: 16, color: color),
          if (icon != null) const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  final String text;
  const EmptyNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18))));
}

// ───────── عرض الوسائط ─────────

class MediaView extends StatelessWidget {
  final String? mediaId;
  final double? height;
  const MediaView({super.key, required this.mediaId, this.height});

  @override
  Widget build(BuildContext context) {
    if (mediaId == null) return const SizedBox.shrink();
    return FutureBuilder<MediaAsset?>(
      future: MediaStore.get(mediaId),
      builder: (context, snap) {
        final a = snap.data;
        if (a == null) return const SizedBox.shrink();
        return FutureBuilder<bool>(
          future: MediaStore.exists(a),
          builder: (context, ex) {
            if (ex.connectionState != ConnectionState.done) return const SizedBox.shrink();
            if (ex.data != true) {
              return const StatusChip(
                  label: 'ملف الوسائط مفقود', color: Colors.orange, icon: Icons.warning);
            }
            switch (a.type) {
              case 'image':
                return FutureBuilder<Uint8List?>(
                  future: MediaStore.bytes(a),
                  builder: (context, bs) {
                    final b = bs.data;
                    if (b == null) return const SizedBox.shrink();
                    return ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: height ?? 260),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(b, fit: BoxFit.contain),
                      ),
                    );
                  },
                );
              case 'audio':
                return _AudioBox(asset: a);
              case 'video':
                return _VideoBox(asset: a, height: height ?? 240);
              default:
                return const SizedBox.shrink();
            }
          },
        );
      },
    );
  }
}

class _AudioBox extends StatefulWidget {
  final MediaAsset asset;
  const _AudioBox({required this.asset});
  @override
  State<_AudioBox> createState() => _AudioBoxState();
}

class _AudioBoxState extends State<_AudioBox> {
  final AudioPlayer _p = AudioPlayer();
  bool playing = false;

  @override
  void initState() {
    super.initState();
    _p.onPlayerComplete.listen((_) {
      if (mounted) setState(() => playing = false);
    });
  }

  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (playing) {
      await _p.stop();
      setState(() => playing = false);
    } else {
      final b = await MediaStore.bytes(widget.asset);
      if (b == null) return;
      await _p.play(BytesSource(b, mimeType: audioMime(MediaStore.extOf(widget.asset))));
      setState(() => playing = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: _toggle,
      icon: Icon(playing ? Icons.stop : Icons.volume_up),
      label: Text(playing ? 'إيقاف الصوت' : 'تشغيل الصوت'),
    );
  }
}

class _VideoBox extends StatefulWidget {
  final MediaAsset asset;
  final double height;
  const _VideoBox({required this.asset, required this.height});
  @override
  State<_VideoBox> createState() => _VideoBoxState();
}

class _VideoBoxState extends State<_VideoBox> {
  VideoPlayerController? _cc;
  bool ready = false;
  VideoPlayerController get _c => _cc!;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = await platformVideoController(widget.asset.path);
      _cc = c;
      await c.initialize();
      if (mounted) setState(() => ready = true);
    } catch (_) {}
  }

  @override
  void dispose() {
    _cc?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const SizedBox(height: 48, child: Center(child: CircularProgressIndicator()));
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.height),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)),
          ListenableBuilder(
            listenable: _c,
            builder: (context, _) => IconButton.filled(
              onPressed: () => _c.value.isPlaying ? _c.pause() : _c.play(),
              icon: Icon(_c.value.isPlaying ? Icons.pause : Icons.play_arrow),
            ),
          ),
        ],
      ),
    );
  }
}


/// زر وسيلة مساعدة بلونها الخاص.
/// [selected]=true: ممتلئ بلون الوسيلة. false: حدود بس (للاختيار).
/// [used]: مستخدمة (باهتة مع علامة ✓). [onTap]=null: معطّلة.
class AidButton extends StatelessWidget {
  final String label;
  final Color color;
  final bool selected;
  final bool used;
  final VoidCallback? onTap;
  final bool dense;
  final bool? faded;
  const AidButton({
    super.key,
    required this.label,
    required this.color,
    this.selected = true,
    this.used = false,
    this.onTap,
    this.dense = false,
    this.faded,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final Color bg;
    final Color fg;
    final Color border;
    if (used) {
      bg = tint(color, 0.12);
      fg = t.muted;
      border = tint(color, 0.35);
    } else if (selected) {
      bg = color;
      fg = Tk.onColor(color);
      border = color;
    } else {
      bg = Colors.transparent;
      fg = t.text;
      border = color;
    }
    final disabled = faded ?? (onTap == null && !used);
    return Opacity(
      opacity: disabled ? 0.45 : 1,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: dense
                ? const EdgeInsets.symmetric(horizontal: 7, vertical: 3)
                : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border, width: 2),
            ),
            child: Text(used ? '$label ✓' : label,
                style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w800,
                    fontSize: dense ? 12 : 14,
                    decoration: used ? TextDecoration.lineThrough : null)),
          ),
        ),
      ),
    );
  }
}


/// زرار تبديل فاتح / داكن (ظاهر في كل الصفحات).
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: dark ? 'الوضع الفاتح' : 'الوضع الداكن',
      visualDensity: VisualDensity.compact,
      onPressed: () => themeController.set(dark ? ThemeMode.light : ThemeMode.dark),
      icon: Icon(dark ? Icons.light_mode : Icons.dark_mode),
    );
  }
}
