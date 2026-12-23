import 'dart:async';

import 'package:flutter/material.dart';

import '../core/sound.dart';
import '../core/tokens.dart';
import '../core/util.dart';

/// مؤقت اللعبة. ما بيبدأ أبداً تلقائياً: لازم المقدّم يضغط "بدء الوقت".
/// سياسة الاسترجاع بعد إغلاق التطبيق: يرجع المؤقت "متوقف" على آخر وقت متبقٍّ
/// محفوظ (بدون احتساب الوقت الحقيقي اللي عدّى والتطبيق مقفول)، والمقدّم يضغط استئناف.
class TimerController extends ChangeNotifier {
  TimerController(int ms, {this.onPersist})
      : originalMs = ms,
        totalMs = ms,
        remainingMs = ms;

  int originalMs;
  int totalMs;
  int remainingMs;
  bool running = false;
  bool started = false;
  bool expired = false;
  final VoidCallback? onPersist;

  Timer? _ticker;
  final Stopwatch _sw = Stopwatch();
  int _base = 0;
  int _sinceSave = 0;

  int get elapsedMs => totalMs - remainingMs;

  void configure(int ms) {
    _stop();
    originalMs = ms;
    totalMs = ms;
    remainingMs = ms;
    started = false;
    expired = false;
    notifyListeners();
  }

  void start() {
    if (started) return;
    started = true;
    expired = false;
    _run();
    Sound.play('timer_start');
    onPersist?.call();
  }

  void _run() {
    running = true;
    _base = remainingMs;
    _sw
      ..reset()
      ..start();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    notifyListeners();
  }

  void _tick() {
    final left = _base - _sw.elapsedMilliseconds;
    if (left <= 0) {
      remainingMs = 0;
      running = false;
      expired = true;
      _stop();
      Sound.play('timer_end');
      onPersist?.call();
      notifyListeners();
      return;
    }
    remainingMs = left;
    _sinceSave += 100;
    if (_sinceSave >= 5000) {
      _sinceSave = 0;
      onPersist?.call();
    }
    notifyListeners();
  }

  void _stop() {
    _ticker?.cancel();
    _ticker = null;
    _sw.stop();
  }

  void pause() {
    if (!running) return;
    // نثبّت القيمة الحالية قبل الإيقاف
    final left = _base - _sw.elapsedMilliseconds;
    remainingMs = left < 0 ? 0 : left;
    running = false;
    _stop();
    onPersist?.call();
    notifyListeners();
  }

  void resume() {
    if (running || !started || expired) return;
    _run();
    onPersist?.call();
  }

  void reset() {
    _stop();
    running = false;
    started = false;
    expired = false;
    totalMs = originalMs;
    remainingMs = originalMs;
    onPersist?.call();
    notifyListeners();
  }

  /// إضافة وقت (مثلاً "وقفة يا مدحت" تضاعف وقت السؤال).
  void addTime(int ms) {
    remainingMs += ms;
    totalMs += ms;
    if (running) {
      _base += ms;
    } else if (expired) {
      expired = false;
    }
    onPersist?.call();
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
        'orig': originalMs,
        'total': totalMs,
        'remaining': remainingMs,
        'started': started,
        'expired': expired,
      };

  void restore(Map<String, dynamic>? j) {
    if (j == null) return;
    _stop();
    originalMs = (j['orig'] as int?) ?? originalMs;
    totalMs = (j['total'] as int?) ?? totalMs;
    remainingMs = (j['remaining'] as int?) ?? remainingMs;
    started = j['started'] == true;
    expired = j['expired'] == true;
    running = false; // يرجع متوقفاً
    notifyListeners();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }
}

class TimerPanel extends StatelessWidget {
  final TimerController controller;
  final String? label;
  final bool compact;

  const TimerPanel({super.key, required this.controller, this.label, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final low = c.started && !c.expired && c.remainingMs <= 10000;
        final Color color = c.expired
            ? t.wrong
            : low
                ? t.wrong
                : t.primary;
        String state;
        IconData icon;
        if (c.expired) {
          state = 'انتهى الوقت';
          icon = Icons.alarm_off;
        } else if (c.running) {
          state = 'شغّال';
          icon = Icons.timer;
        } else if (c.started) {
          state = 'متوقف';
          icon = Icons.pause_circle;
        } else {
          state = 'لم يبدأ';
          icon = Icons.hourglass_empty;
        }
        final ratio = c.totalMs == 0 ? 0.0 : (c.remainingMs / c.totalMs).clamp(0.0, 1.0);
        return Container(
          padding: EdgeInsets.all(compact ? 8 : 12),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color, width: 2.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (label != null)
                Text(label!, style: const TextStyle(fontWeight: FontWeight.w800)),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: color, size: compact ? 20 : 26),
                  const SizedBox(width: 8),
                  Text(
                    fmtMs(c.remainingMs),
                    style: TextStyle(
                      fontSize: compact ? 30 : 44,
                      fontWeight: FontWeight.w900,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Text(state, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 8,
                  color: color,
                  backgroundColor: tint(color, 0.18),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (!c.started)
                    FilledButton.icon(
                      onPressed: c.start,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('بدء الوقت'),
                    )
                  else if (c.running)
                    FilledButton.tonalIcon(
                      onPressed: c.pause,
                      icon: const Icon(Icons.pause),
                      label: const Text('إيقاف مؤقت'),
                    )
                  else if (!c.expired)
                    FilledButton.icon(
                      onPressed: c.resume,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('استئناف'),
                    ),
                  OutlinedButton.icon(
                    onPressed: c.reset,
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('إعادة'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
