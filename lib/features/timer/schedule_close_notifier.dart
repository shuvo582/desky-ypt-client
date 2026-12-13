import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sleep timer for the study counter: stops the running counter after a
/// duration the user picked (15/30/45/60 min chips or a custom minute count).
/// When the deadline hits, the registered callback runs; that is wired by the
/// timer screen to `TimerNotifier.stopStudy()`, the same path as the STOP
/// button, so the session syncs and the app stays open. The PC and the app
/// are never touched. If no session is running when the deadline hits, the
/// schedule is simply cleared.
class ScheduleCloseState {
  /// Absolute deadline; null when nothing is scheduled.
  final DateTime? closeAt;

  /// Seconds left, refreshed every second while scheduled.
  final int? remainingSeconds;

  const ScheduleCloseState({this.closeAt, this.remainingSeconds});

  bool get isScheduled => closeAt != null;

  ScheduleCloseState copyWith({DateTime? closeAt, int? remainingSeconds}) {
    return ScheduleCloseState(
      closeAt: closeAt ?? this.closeAt,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    );
  }
}

class ScheduleCloseNotifier extends StateNotifier<ScheduleCloseState> {
  Timer? _ticker;
  Future<void> Function()? _onFire;
  bool _fired = false;

  ScheduleCloseNotifier() : super(const ScheduleCloseState());

  /// Wired by the timer screen to the counter's stop path.
  void setExitCallback(Future<void> Function() cb) {
    _onFire = cb;
  }

  /// Schedules (or reschedules) the counter stop in [duration] from now.
  void schedule(Duration duration) {
    _ticker?.cancel();
    _fired = false;
    final closeAt = DateTime.now().add(duration);
    state = ScheduleCloseState(closeAt: closeAt, remainingSeconds: duration.inSeconds);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _tick();
    });
  }

  /// Cancels the schedule without stopping the counter.
  void cancel() {
    _ticker?.cancel();
    _ticker = null;
    _fired = false;
    state = const ScheduleCloseState();
  }

  void _tick() {
    if (!mounted) return;
    final closeAt = state.closeAt;
    if (closeAt == null) return;
    final remaining = closeAt.difference(DateTime.now()).inSeconds;
    if (remaining <= 0) {
      _ticker?.cancel();
      _ticker = null;
      state = const ScheduleCloseState();
      if (!_fired) {
        _fired = true;
        try {
          _onFire?.call();
        } catch (_) {}
      }
    } else {
      state = state.copyWith(remainingSeconds: remaining);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}

final scheduleCloseNotifierProvider =
    StateNotifierProvider<ScheduleCloseNotifier, ScheduleCloseState>((ref) {
  return ScheduleCloseNotifier();
});
