import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_exception.dart';
import '../../core/utils/json_utils.dart';
import '../../core/utils/study_day_helper.dart';
import '../../data/models/subject_model.dart';
import '../../data/repositories/subject_repository.dart';
import '../../data/repositories/timer_repository.dart';
import '../../data/repositories/offline_sync_repository.dart';
import '../auth/auth_notifier.dart';
import '../settings/settings_notifier.dart';
import '../../core/localization/app_translation.dart';
import 'offline_sync_notifier.dart';
import 'timer_session_store.dart';

enum TimerMode {
  stopwatch,
  pomodoro,
}

enum PomodoroPhase {
  focus,
  shortBreak,
  longBreak,
}


final timerRepositoryProvider = Provider<TimerRepository>((ref) {
  return TimerRepository();
});

final timerSessionStoreProvider = Provider<TimerSessionStore>((ref) {
  return TimerSessionStore();
});

class TimerState {
  final bool isRunning;
  final bool isPaused;
  final int sessionElapsedMs;
  final int lastSyncedSessionElapsedMs;
  final int todayTotalMs;
  final int sessionRestMs;
  final int todayRestMs;
  final int dailyGoalMinutes;
  final SubjectModel? currentSubject;
  final List<SubjectModel> subjects;
  final DateTime? sessionStartAt;
  final DateTime? restStartAt;
  final String lastStudyDate;
  final int studiconId;

  final TimerMode mode;
  final PomodoroPhase pomodoroPhase;
  final int currentPomodoroCycle;
  final int totalPomodoroCycles;
  final int pomodoroFocusMinutes;
  final int pomodoroShortBreakMinutes;
  final int pomodoroLongBreakMinutes;
  final int pomodoroRemainingMs;
  final bool autoStartBreaks;
  final bool autoStartFocus;

  const TimerState({
    this.isRunning = false,
    this.isPaused = false,
    this.sessionElapsedMs = 0,
    this.lastSyncedSessionElapsedMs = 0,
    this.todayTotalMs = 0,
    this.sessionRestMs = 0,
    this.todayRestMs = 0,
    this.dailyGoalMinutes = 360,
    this.currentSubject,
    this.subjects = const [],
    this.sessionStartAt,
    this.restStartAt,
    this.lastStudyDate = '',
    this.studiconId = -1,
    this.mode = TimerMode.stopwatch,
    this.pomodoroPhase = PomodoroPhase.focus,
    this.currentPomodoroCycle = 1,
    this.totalPomodoroCycles = 4,
    this.pomodoroFocusMinutes = 25,
    this.pomodoroShortBreakMinutes = 5,
    this.pomodoroLongBreakMinutes = 15,
    this.pomodoroRemainingMs = 25 * 60 * 1000,
    this.autoStartBreaks = false,
    this.autoStartFocus = false,
  });

  TimerState copyWith({
    bool? isRunning,
    bool? isPaused,
    int? sessionElapsedMs,
    int? lastSyncedSessionElapsedMs,
    int? todayTotalMs,
    int? sessionRestMs,
    int? todayRestMs,
    int? dailyGoalMinutes,
    SubjectModel? currentSubject,
    List<SubjectModel>? subjects,
    DateTime? sessionStartAt,
    DateTime? restStartAt,
    String? lastStudyDate,
    int? studiconId,
    TimerMode? mode,
    PomodoroPhase? pomodoroPhase,
    int? currentPomodoroCycle,
    int? totalPomodoroCycles,
    int? pomodoroFocusMinutes,
    int? pomodoroShortBreakMinutes,
    int? pomodoroLongBreakMinutes,
    int? pomodoroRemainingMs,
    bool? autoStartBreaks,
    bool? autoStartFocus,
  }) {
    return TimerState(
      isRunning: isRunning ?? this.isRunning,
      isPaused: isPaused ?? this.isPaused,
      sessionElapsedMs: sessionElapsedMs ?? this.sessionElapsedMs,
      lastSyncedSessionElapsedMs: lastSyncedSessionElapsedMs ?? this.lastSyncedSessionElapsedMs,
      todayTotalMs: todayTotalMs ?? this.todayTotalMs,
      sessionRestMs: sessionRestMs ?? this.sessionRestMs,
      todayRestMs: todayRestMs ?? this.todayRestMs,
      dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
      currentSubject: currentSubject ?? this.currentSubject,
      subjects: subjects ?? this.subjects,
      sessionStartAt: sessionStartAt ?? this.sessionStartAt,
      restStartAt: restStartAt ?? this.restStartAt,
      lastStudyDate: lastStudyDate ?? this.lastStudyDate,
      studiconId: studiconId ?? this.studiconId,
      mode: mode ?? this.mode,
      pomodoroPhase: pomodoroPhase ?? this.pomodoroPhase,
      currentPomodoroCycle: currentPomodoroCycle ?? this.currentPomodoroCycle,
      totalPomodoroCycles: totalPomodoroCycles ?? this.totalPomodoroCycles,
      pomodoroFocusMinutes: pomodoroFocusMinutes ?? this.pomodoroFocusMinutes,
      pomodoroShortBreakMinutes: pomodoroShortBreakMinutes ?? this.pomodoroShortBreakMinutes,
      pomodoroLongBreakMinutes: pomodoroLongBreakMinutes ?? this.pomodoroLongBreakMinutes,
      pomodoroRemainingMs: pomodoroRemainingMs ?? this.pomodoroRemainingMs,
      autoStartBreaks: autoStartBreaks ?? this.autoStartBreaks,
      autoStartFocus: autoStartFocus ?? this.autoStartFocus,
    );
  }
}

class TimerNotifier extends StateNotifier<TimerState> {
  final TimerRepository _timerRepository;
  final SubjectRepository _subjectRepository;
  final OfflineSyncRepository? _offlineSyncRepository;
  final TimerSessionStore _sessionStore;
  final String? _initialSubjectTitle;
  Timer? _ticker;
  Timer? _dayResetTimer;
  Timer? _reconcileTimer;
  int _dayResetHour;
  int _accumulatedSessionMs = 0;
  int _accumulatedRestMs = 0;
  int _segmentStartRemainingMs = 0;
  bool _reconciling = false;
  DateTime? _lastReconcileAt;
  DateTime? _lastFullReloadAt;

  /// Whether the server has ever confirmed this session as running.
  ///
  /// The server lags behind `/study/start`: right after a successful start the
  /// profile still reports `is: false`, and stopping on that first poll used to
  /// kill a timer the user had just started. This flag only turns true once a
  /// poll actually observes the session running, so a later `is: false` is a
  /// real stop made by another device.
  bool _serverConfirmedSession = false;
  String _language;
  String _timezone;
  Duration _gmtOffset;

  /// Completes once the persisted session (if any) has been restored and the
  /// first server reconciliation finished.
  late final Future<void> ready;

  TimerNotifier({
    required TimerRepository timerRepository,
    required SubjectRepository subjectRepository,
    OfflineSyncRepository? offlineSyncRepository,
    TimerSessionStore? sessionStore,
    int userStudiconId = -1,
    int dayResetHour = 5,
    String? initialSubjectTitle,
    String language = 'pt',
    String timezone = 'America/Sao_Paulo',
    Duration? gmtOffset,
  })  : _timerRepository = timerRepository,
        _subjectRepository = subjectRepository,
        _offlineSyncRepository = offlineSyncRepository,
        _sessionStore = sessionStore ?? TimerSessionStore(),
        _dayResetHour = dayResetHour,
        _initialSubjectTitle = initialSubjectTitle,
        _language = language,
        _timezone = timezone,
        _gmtOffset = gmtOffset ?? DateTime.now().timeZoneOffset,
        super(TimerState(
          studiconId: userStudiconId,
          lastStudyDate: StudyDayHelper.studyDateYmd(
            DateTime.now(),
            gmtOffset: gmtOffset ?? DateTime.now().timeZoneOffset,
            resetHour: dayResetHour,
          ),
        )) {
    loadSubjects();
    _dayResetTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _checkStudyDateReset();
    });
    ready = _bootstrap();
  }

  Future<void> _bootstrap() async {
    // Sessions queued during a shutdown/logout must reach the server before
    // the first reconcile: otherwise the server still reports "studying" and
    // the stale session is adopted here, resurrecting the ghost timer.
    try {
      await _offlineSyncRepository?.syncAllPending();
    } catch (_) {}
    final snapshot = await _sessionStore.load();
    if (!mounted) return;
    if (snapshot != null) {
      _restoreFromSnapshot(snapshot);
    }
    await reconcileWithServer();
    if (!mounted) return;
    _ensureReconcileTimer();
  }

  void _ensureReconcileTimer() {
    // The poll keeps the desktop aware of sessions started/stopped on the
    // phone. While a session is running it ticks every 5 s so a stop on the
    // phone reaches the desktop quickly; when idle it backs off to 20 s and
    // only refreshes the idle totals every 60 s.
    _reconcileTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
      final now = DateTime.now();
      if (!state.isRunning) {
        final last = _lastReconcileAt;
        if (last != null && now.difference(last) < const Duration(seconds: 20)) {
          return;
        }
      }
      _lastReconcileAt = now;
      reconcileWithServer();
      final lastReload = _lastFullReloadAt;
      if (!state.isRunning &&
          (lastReload == null ||
              now.difference(lastReload) >= const Duration(seconds: 60))) {
        _lastFullReloadAt = now;
        loadSubjects();
      }
    });
  }

  void _cancelReconcileTimer() {
    _reconcileTimer?.cancel();
    _reconcileTimer = null;
  }

  void _restoreFromSnapshot(TimerSessionSnapshot snapshot) {
    final startAt = snapshot.startAt.toLocal();
    final elapsed = DateTime.now().difference(startAt).inMilliseconds;
    final subject = _findSubject(snapshot.subjectId, snapshot.subjectTitle);

    _accumulatedSessionMs = 0;
    _accumulatedRestMs = 0;
    _segmentStartRemainingMs = state.pomodoroRemainingMs;

    state = state.copyWith(
      isRunning: true,
      isPaused: false,
      mode: TimerMode.stopwatch,
      sessionStartAt: startAt,
      sessionElapsedMs: elapsed > 0 ? elapsed : 0,
      todayTotalMs: state.todayTotalMs > elapsed ? state.todayTotalMs : elapsed,
      currentSubject: subject ?? state.currentSubject,
    );
    _serverConfirmedSession = false;
    _startTicker();
    debugPrint('[timer] restored local session started at ${snapshot.startAt.toIso8601String()}');
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _handleTick();
    });
    _ensureReconcileTimer();
  }

  SubjectModel? _findSubject(int id, String title) {
    for (final subject in state.subjects) {
      if (subject.id == id) return subject;
    }
    for (final subject in state.subjects) {
      if (subject.title == title) return subject;
    }
    return null;
  }

  /// Reconciles the local timer with the account-wide YPT session.
  ///
  /// `POST /user/v2/reload/info` is the authoritative source (`p.is` plus
  /// `p.st` / `p.sp`), because `/logs/day` can keep an old `dl.sp` after a stop
  /// made on the phone. The day log is still used as a fallback for the start
  /// instant, subject and stop time when the profile payload is incomplete.
  Future<void> reconcileWithServer() async {
    if (_reconciling) return;
    _reconciling = true;
    try {
      final status = await _timerRepository.fetchSessionStatus(
        language: _language,
        timezone: _timezone,
      );
      if (!mounted) return;

      // The network is clearly back if this read succeeded: flush sessions
      // queued while offline (e.g. a stop pressed with Wi-Fi down) so they
      // reach the server without waiting for a manual sync or a reboot.
      // Only when idle: flushing while a live session runs would double-post.
      if (!state.isRunning && state.sessionStartAt == null) {
        try {
          final hadPending =
              await _offlineSyncRepository?.getPendingSessions() ?? const [];
          if (hadPending.isNotEmpty) {
            await _offlineSyncRepository?.syncAllPending();
          }
        } catch (_) {}
      }

      bool? isStudying = _statusIsStudying(status);
      DateTime? serverStart = status?.startAt;
      DateTime? serverStop = status?.stopAt;

      final needsDayLog = isStudying == null ||
          serverStart == null ||
          (isStudying && !state.isRunning) ||
          (!isStudying && state.isRunning && serverStop == null);
      Map<String, dynamic>? dl;
      if (needsDayLog) {
        final log = await _timerRepository.fetchDailyLog(
          DateTime.now(),
          gmtOffset: _gmtOffset,
          resetHour: _dayResetHour,
        );
        if (!mounted) return;
        final rawDl = log?['dl'];
        if (rawDl is Map) {
          dl = Map<String, dynamic>.from(rawDl);
          isStudying ??= _serverIsStudying(dl);
          serverStart ??= _parseServerInstant(dl['st']);
          serverStop ??= _parseServerInstant(dl['sp']);
        }
      }

      if (isStudying == null) {
        debugPrint('[timer] reconcile has no session signal; keeping local state');
        return;
      }

      if (isStudying && !state.isRunning) {
        await _adoptServerSession(dl ?? <String, dynamic>{}, startAt: serverStart);
      } else if (isStudying && state.isRunning) {
        _serverConfirmedSession = true;
      } else if (!isStudying && state.isRunning) {
        // A running session is only stopped when the server actually knows
        // about it: either a poll observed it running earlier, or the stop
        // instant is later than our start. Otherwise this is start-up lag and
        // the session the user started is kept.
        final startAt = state.sessionStartAt;
        final serverSawTheStop =
            serverStop != null && startAt != null && serverStop.isAfter(startAt);

        if (_serverConfirmedSession || serverSawTheStop) {
          await _stopFromServer();
        } else {
          debugPrint(
            '[timer] server still reports no active session; keeping the local '
            'session instead of stopping it',
          );
        }
      }
    } catch (e) {
      // Never let a reconcile failure go unnoticed: the timer silently stops
      // tracking phone sessions otherwise.
      debugPrint('[timer] reconcileWithServer failed: $e');
    } finally {
      _reconciling = false;
    }
  }

  bool? _statusIsStudying(TimerSessionStatus? status) {
    if (status == null) return null;
    if (status.isStudying != null) return status.isStudying;
    final start = status.startAt;
    if (start == null) return null;
    return _instantIsStudying(start, status.stopAt);
  }

  Future<void> _adoptServerSession(
    Map<String, dynamic> dl, {
    DateTime? startAt,
  }) async {
    final effectiveStart =
        startAt ?? _parseServerInstant(dl['st']) ?? DateTime.now();
    final subject = _findSubject(-1, _lastSessionSubject(dl)) ?? state.currentSubject;
    final elapsed = DateTime.now().difference(effectiveStart).inMilliseconds;

    _accumulatedSessionMs = 0;
    _accumulatedRestMs = 0;
    _segmentStartRemainingMs = state.pomodoroRemainingMs;

    state = state.copyWith(
      isRunning: true,
      isPaused: false,
      mode: TimerMode.stopwatch,
      sessionStartAt: effectiveStart,
      sessionElapsedMs: elapsed > 0 ? elapsed : 0,
      todayTotalMs: elapsed > state.todayTotalMs ? elapsed : state.todayTotalMs,
      currentSubject: subject ?? state.currentSubject,
    );
    _serverConfirmedSession = true;
    _startTicker();
    await _saveSnapshot();
    debugPrint(
      '[timer] adopted active ypt session started at '
      '${effectiveStart.toIso8601String()}',
    );
  }

  /// Stops the running timer when it is the stale session adopted from the
  /// server after a shutdown, now that the offline queue has closed it.
  ///
  /// A running timer is only the ghost when it started before the synced
  /// session ended; a fresh timer started after reboot (after the synced stop
  /// instant) is left untouched.
  Future<void> stopIfMatchesOfflineSync({
    required DateTime sessionStartAt,
    required DateTime sessionStopAt,
  }) async {
    final startAt = state.sessionStartAt;
    final isGhost =
        state.isRunning && startAt != null && startAt.isBefore(sessionStopAt);
    if (isGhost) {
      await _stopFromServer();
    }
    await reconcileWithServer();
  }

  Future<void> _stopFromServer() async {
    _ticker?.cancel();
    _accumulatedSessionMs = 0;
    _accumulatedRestMs = 0;
    state = state.copyWith(
      isRunning: false,
      isPaused: false,
      sessionStartAt: null,
      restStartAt: null,
      sessionElapsedMs: 0,
      lastSyncedSessionElapsedMs: 0,
      sessionRestMs: 0,
    );
    _serverConfirmedSession = false;
    await _sessionStore.clear();
    debugPrint('[timer] ypt reports no active session; local timer cleared');
  }

  DateTime? _parseServerInstant(dynamic raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim())?.toLocal();
  }

  /// Whether YPT currently has a study session open for this day log.
  ///
  /// `dl.is` is authoritative when present. The live `/logs/day` payload omits
  /// it, so fall back to the instants: `st` is the start of the current/most
  /// recent session and `sp` its stop. A stop at or after the start means the
  /// session is closed; a newer (or absent) stop means it is still running.
  /// Returns null when neither signal is available, leaving state untouched.
  bool? _serverIsStudying(Map dl) {
    final explicit = dl['is'];
    if (explicit is bool) return explicit;

    final start = _parseServerInstant(dl['st']);
    if (start == null) return null;
    return _instantIsStudying(start, _parseServerInstant(dl['sp']));
  }

  bool _instantIsStudying(DateTime start, DateTime? stop) {
    if (stop == null) return true;
    return stop.isBefore(start);
  }

  String _lastSessionSubject(Map<String, dynamic> dl) {
    final sessions = dl['ls'];
    if (sessions is List && sessions.isNotEmpty) {
      final last = sessions.last;
      if (last is Map && last['sb'] is String) return last['sb'] as String;
    }
    final single = dl['sb'];
    return single is String ? single : '';
  }

  Future<void> _saveSnapshot() async {
    if (!mounted) return;
    final subject = state.currentSubject;
    final startAt = state.sessionStartAt;
    if (subject == null || startAt == null || !state.isRunning) return;
    await _sessionStore.save(TimerSessionSnapshot(
      subjectId: subject.id,
      subjectTitle: subject.title,
      startAt: startAt.toUtc(),
    ));
  }

  void setLocale({
    String? language,
    String? timezone,
    Duration? gmtOffset,
  }) {
    final nextLanguage = language ?? _language;
    final nextTimezone = timezone ?? _timezone;
    final nextOffset = gmtOffset ?? _gmtOffset;
    if (nextLanguage == _language &&
        nextTimezone == _timezone &&
        nextOffset == _gmtOffset) {
      return;
    }
    _language = nextLanguage;
    _timezone = nextTimezone;
    _gmtOffset = nextOffset;
    _checkStudyDateReset();
    loadSubjects();
  }

  void updateStudiconId(int newStudiconId) {
    if (state.studiconId != newStudiconId) {
      state = state.copyWith(studiconId: newStudiconId);
    }
  }

  void handleLogout() {
    _ticker?.cancel();
    _cancelReconcileTimer();
    _accumulatedSessionMs = 0;
    _accumulatedRestMs = 0;
    _segmentStartRemainingMs = 0;
    _sessionStore.clear();
    state = TimerState(
      studiconId: -1,
      lastStudyDate: StudyDayHelper.studyDateYmd(
      DateTime.now(),
      gmtOffset: _gmtOffset,
      resetHour: _dayResetHour,
    ),
    );
  }

  void setDayResetHour(int hour) {
    if (_dayResetHour == hour) return;
    _dayResetHour = hour;
    _checkStudyDateReset();
  }

  void _checkStudyDateReset() {
    final currentStudyDate = StudyDayHelper.studyDateYmd(
      DateTime.now(),
      gmtOffset: _gmtOffset,
      resetHour: _dayResetHour,
    );
    if (state.lastStudyDate.isNotEmpty && state.lastStudyDate != currentStudyDate) {
      final resetSubjects = state.subjects.map((s) => s.copyWith(studyMs: 0)).toList();
      final resetCurrent = state.currentSubject?.copyWith(studyMs: 0);
      state = state.copyWith(
        todayTotalMs: 0,
        todayRestMs: 0,
        subjects: resetSubjects,
        currentSubject: resetCurrent,
        lastStudyDate: currentStudyDate,
      );
      loadSubjects();
    }
  }

  Future<void> loadSubjects() async {
    try {
      final result = await _subjectRepository.fetchSubjectsData(
        language: _language,
        timezone: _timezone,
      );
      if (!mounted) return;
      final subjects = result.subjects.isNotEmpty ? result.subjects : state.subjects;
      final current = subjects.isNotEmpty
          ? (state.currentSubject != null && subjects.any((s) => s.id == state.currentSubject!.id)
              ? subjects.firstWhere((s) => s.id == state.currentSubject!.id)
              : subjects.first)
          : null;

      final effectiveTodayTotal = state.isRunning
          ? (state.todayTotalMs > result.todayTotalMs ? state.todayTotalMs : result.todayTotalMs)
          : result.todayTotalMs;

      state = state.copyWith(
        subjects: subjects,
        currentSubject: (state.isRunning && state.currentSubject != null) ? state.currentSubject : current,
        todayTotalMs: effectiveTodayTotal,
        todayRestMs: (state.isRunning && state.isPaused) ? state.todayRestMs : result.todayRestMs,
        lastStudyDate: StudyDayHelper.studyDateYmd(
      DateTime.now(),
      gmtOffset: _gmtOffset,
      resetHour: _dayResetHour,
    ),
      );
    } catch (e) {
      debugPrint('[timer] loadSubjects failed: $e');
      if (!mounted) return;
      if (state.subjects.isEmpty) {
        final fallbackSubject = SubjectModel(
          id: 1,
          title: _initialSubjectTitle ?? trMsg('initial_subject', fallback: 'Matéria Inicial'),
          colorInt: 4292557552,
        );
        state = state.copyWith(
          subjects: [fallbackSubject],
          currentSubject: fallbackSubject,
        );
      }
    }
  }

  void selectSubject(SubjectModel subject) {
    if (state.isRunning) return;
    state = state.copyWith(
      currentSubject: subject,
      sessionElapsedMs: 0,
      lastSyncedSessionElapsedMs: 0,
    );
  }

  void setTimerMode(TimerMode mode) {
    if (state.isRunning) return;
    state = state.copyWith(
      mode: mode,
      isPaused: false,
      sessionElapsedMs: 0,
      lastSyncedSessionElapsedMs: 0,
      pomodoroRemainingMs: state.pomodoroFocusMinutes * 60 * 1000,
      pomodoroPhase: PomodoroPhase.focus,
    );
  }

  void setDailyGoalMinutes(int minutes) {
    state = state.copyWith(dailyGoalMinutes: minutes);
  }

  void configurePomodoro({
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? totalCycles,
    bool? autoStartBreaks,
    bool? autoStartFocus,
  }) {
    final newFocus = focusMinutes ?? state.pomodoroFocusMinutes;
    final newShort = shortBreakMinutes ?? state.pomodoroShortBreakMinutes;
    final newLong = longBreakMinutes ?? state.pomodoroLongBreakMinutes;
    final newCycles = totalCycles ?? state.totalPomodoroCycles;
    final newAutoBreaks = autoStartBreaks ?? state.autoStartBreaks;
    final newAutoFocus = autoStartFocus ?? state.autoStartFocus;

    int newRemaining = state.pomodoroRemainingMs;
    if (!state.isRunning) {
      if (state.pomodoroPhase == PomodoroPhase.focus) {
        newRemaining = newFocus * 60 * 1000;
      } else if (state.pomodoroPhase == PomodoroPhase.shortBreak) {
        newRemaining = newShort * 60 * 1000;
      } else {
        newRemaining = newLong * 60 * 1000;
      }
    }

    state = state.copyWith(
      pomodoroFocusMinutes: newFocus,
      pomodoroShortBreakMinutes: newShort,
      pomodoroLongBreakMinutes: newLong,
      totalPomodoroCycles: newCycles,
      autoStartBreaks: newAutoBreaks,
      autoStartFocus: newAutoFocus,
      pomodoroRemainingMs: newRemaining,
    );
  }

  Future<void> startStudy({int? taskId}) async {
    _checkStudyDateReset();
    if (state.currentSubject == null &&
        state.pomodoroPhase == PomodoroPhase.focus) {
      return;
    }
    final now = DateTime.now();

    if (state.pomodoroPhase == PomodoroPhase.focus && state.currentSubject != null) {
      _serverConfirmedSession = false;
      try {
        final accepted = await _timerRepository.startStudy(
          subjectTitle: state.currentSubject!.title,
          subjectId: state.currentSubject!.id,
          startAt: now,
          taskId: taskId,
        );
        // An explicit refusal is not an offline start: do not run or navigate.
        if (!accepted) return;
        // Do not treat the accepted start as proof the session is visible yet:
        // the next reconcile observes it running before a later `is: false`
        // counts as a stop made elsewhere.
        _serverConfirmedSession = false;
      } catch (_) {
        // Transport failures retain the existing offline local-start behavior.
        _serverConfirmedSession = false;
      }
    }

    _accumulatedSessionMs = state.sessionElapsedMs;
    _accumulatedRestMs = 0;
    _segmentStartRemainingMs = state.pomodoroRemainingMs;

    state = state.copyWith(
      isRunning: true,
      isPaused: false,
      sessionStartAt: now,
      restStartAt: null,
      sessionRestMs: 0,
    );

    _ticker?.cancel();
    _startTicker();
    await _saveSnapshot();
  }

  void _handleTick() {
    // A tick can fire between cancel() and the actual timer teardown; never
    // touch state after dispose.
    if (!mounted) return;
    _checkStudyDateReset();
    final now = DateTime.now();

    if (state.isPaused) {
      // Rest time is wall-clock based on restStartAt. When it is null there is
      // no rest segment to advance (pauseStudy/break phases always set it), so
      // the old fixed +1000ms/tick fallback only added drift and is dropped.
      if (state.restStartAt != null) {
        final elapsedRest = now.difference(state.restStartAt!).inMilliseconds;
        final newRestMs = _accumulatedRestMs + elapsedRest;
        final delta = newRestMs - state.sessionRestMs;
        state = state.copyWith(
          sessionRestMs: newRestMs,
          todayRestMs: state.todayRestMs + (delta > 0 ? delta : 0),
        );
      }
      return;
    }

    if (state.mode == TimerMode.stopwatch) {
      if (state.sessionStartAt != null) {
        final elapsedInSegment = now.difference(state.sessionStartAt!).inMilliseconds;
        final newSessionMs = _accumulatedSessionMs + elapsedInSegment;
        final delta = newSessionMs - state.sessionElapsedMs;
        state = state.copyWith(
          sessionElapsedMs: newSessionMs,
          todayTotalMs: state.todayTotalMs + (delta > 0 ? delta : 0),
        );
      } else {
        final newSessionMs = state.sessionElapsedMs + 1000;
        final newTodayMs = state.todayTotalMs + 1000;
        state = state.copyWith(
          sessionElapsedMs: newSessionMs,
          todayTotalMs: newTodayMs,
        );
      }
    } else {
      if (state.pomodoroPhase == PomodoroPhase.focus) {
        int delta = 1000;
        int newSessionMs = state.sessionElapsedMs + 1000;
        int newRemaining = state.pomodoroRemainingMs - 1000;

        if (state.sessionStartAt != null) {
          final elapsedInSegment = now.difference(state.sessionStartAt!).inMilliseconds;
          newSessionMs = _accumulatedSessionMs + elapsedInSegment;
          delta = newSessionMs - state.sessionElapsedMs;
          newRemaining = _segmentStartRemainingMs - elapsedInSegment;
        }

        if (newRemaining <= 0) {
          _advancePomodoroPhase();
        } else {
          state = state.copyWith(
            sessionElapsedMs: newSessionMs,
            todayTotalMs: state.todayTotalMs + (delta > 0 ? delta : 0),
            pomodoroRemainingMs: newRemaining,
          );
        }
      } else {
        int delta = 1000;
        int newRestMs = state.sessionRestMs + 1000;
        int newRemaining = state.pomodoroRemainingMs - 1000;

        if (state.restStartAt != null) {
          final elapsedRest = now.difference(state.restStartAt!).inMilliseconds;
          newRestMs = _accumulatedRestMs + elapsedRest;
          delta = newRestMs - state.sessionRestMs;
          newRemaining = _segmentStartRemainingMs - elapsedRest;
        }

        if (newRemaining <= 0) {
          _advancePomodoroPhase();
        } else {
          state = state.copyWith(
            sessionRestMs: newRestMs,
            todayRestMs: state.todayRestMs + (delta > 0 ? delta : 0),
            pomodoroRemainingMs: newRemaining,
          );
        }
      }
    }
  }

  Future<void> _advancePomodoroPhase() async {
    final now = DateTime.now();

    if (state.pomodoroPhase == PomodoroPhase.focus) {
      await _syncCompletedFocusSession();

      final isLongBreak = state.currentPomodoroCycle >= state.totalPomodoroCycles;
      final breakMinutes = isLongBreak
          ? state.pomodoroLongBreakMinutes
          : state.pomodoroShortBreakMinutes;
      final targetBreakRemaining = breakMinutes * 60 * 1000;

      _accumulatedSessionMs = 0;
      _accumulatedRestMs = 0;
      _segmentStartRemainingMs = targetBreakRemaining;

      if (isLongBreak) {
        state = state.copyWith(
          pomodoroPhase: PomodoroPhase.longBreak,
          pomodoroRemainingMs: targetBreakRemaining,
          currentPomodoroCycle: 1,
          isRunning: state.autoStartBreaks,
          isPaused: !state.autoStartBreaks,
          sessionElapsedMs: 0,
          lastSyncedSessionElapsedMs: 0,
          sessionStartAt: null,
          restStartAt: now,
          sessionRestMs: 0,
        );
      } else {
        state = state.copyWith(
          pomodoroPhase: PomodoroPhase.shortBreak,
          pomodoroRemainingMs: targetBreakRemaining,
          currentPomodoroCycle: state.currentPomodoroCycle + 1,
          isRunning: state.autoStartBreaks,
          isPaused: !state.autoStartBreaks,
          sessionElapsedMs: 0,
          lastSyncedSessionElapsedMs: 0,
          sessionStartAt: null,
          restStartAt: now,
          sessionRestMs: 0,
        );
      }

      if (!state.autoStartBreaks) {
        _ticker?.cancel();
      }
    } else {
      if (state.autoStartFocus && state.currentSubject != null) {
        try {
          await _timerRepository.startStudy(
            subjectTitle: state.currentSubject!.title,
            subjectId: state.currentSubject!.id,
            startAt: now,
          );
        } catch (_) {}
      }

      final focusTargetRemaining = state.pomodoroFocusMinutes * 60 * 1000;
      _accumulatedSessionMs = 0;
      _accumulatedRestMs = 0;
      _segmentStartRemainingMs = focusTargetRemaining;

      state = state.copyWith(
        pomodoroPhase: PomodoroPhase.focus,
        pomodoroRemainingMs: focusTargetRemaining,
        isRunning: state.autoStartFocus,
        isPaused: !state.autoStartFocus,
        sessionElapsedMs: 0,
        lastSyncedSessionElapsedMs: 0,
        sessionStartAt: state.autoStartFocus ? now : null,
        restStartAt: null,
        sessionRestMs: 0,
      );

      if (!state.autoStartFocus) {
        _ticker?.cancel();
      }
    }

    if (state.isRunning) {
      await _saveSnapshot();
    } else {
      await _sessionStore.clear();
    }
  }

  Future<void> _syncCompletedFocusSession() async {
    int elapsed = state.sessionElapsedMs - state.lastSyncedSessionElapsedMs;
    final now = DateTime.now();
    if (elapsed <= 0 && state.sessionStartAt != null) {
      elapsed = now.difference(state.sessionStartAt!).inMilliseconds;
    }
    final currentSub = state.currentSubject;

    if (currentSub != null && (elapsed > 0 || state.isRunning)) {
      final safeElapsed = elapsed > 0 ? elapsed : 0;
      final startAt = state.sessionStartAt ?? now.subtract(Duration(milliseconds: safeElapsed));
      final stopAt = startAt.add(Duration(milliseconds: safeElapsed));
      try {
        final res = await _timerRepository.stopStudy(
          subjectTitle: currentSub.title,
          subjectId: currentSub.id,
          startAt: startAt,
          stopAt: stopAt,
          studyMs: safeElapsed,
        ).timeout(const Duration(seconds: 3), onTimeout: () => null);

        if (res != null) {
          final dl = res['dl'] as Map<String, dynamic>?;
          final serverTotalMs = safeInt(dl?['sm'] ?? dl?['tp']);
          final updatedSubjects = state.subjects.map((s) {
            if (s.id == currentSub.id) {
              return s.copyWith(studyMs: s.studyMs + safeElapsed);
            }
            return s;
          }).toList();

          state = state.copyWith(
            lastSyncedSessionElapsedMs: state.sessionElapsedMs,
            subjects: updatedSubjects,
            todayTotalMs: serverTotalMs > 0 ? serverTotalMs : state.todayTotalMs,
            currentSubject: currentSub.copyWith(studyMs: currentSub.studyMs + safeElapsed),
          );
        } else {
          state = state.copyWith(lastSyncedSessionElapsedMs: state.sessionElapsedMs);
          await _offlineSyncRepository?.enqueueSession(
            subjectId: currentSub.id,
            subjectTitle: currentSub.title,
            startAt: startAt,
            stopAt: stopAt,
            studyMs: safeElapsed,
          );
        }
      } catch (_) {
        state = state.copyWith(lastSyncedSessionElapsedMs: state.sessionElapsedMs);
        await _offlineSyncRepository?.enqueueSession(
          subjectId: currentSub.id,
          subjectTitle: currentSub.title,
          startAt: startAt,
          stopAt: stopAt,
          studyMs: safeElapsed,
        );
      }
    }
  }

  Future<void> skipPomodoroPhase() async {
    await _advancePomodoroPhase();
  }

  Future<void> pauseStudy() async {
    final now = DateTime.now();
    await _syncCompletedFocusSession();

    _accumulatedRestMs = 0;
    _accumulatedSessionMs = state.sessionElapsedMs;

    state = state.copyWith(
      isRunning: false,
      isPaused: true,
      sessionStartAt: null,
      restStartAt: now,
      sessionRestMs: 0,
    );

    _ticker?.cancel();
    // Keep the server poll alive while paused so a session resumed from the
    // phone still reconciles; stopStudy()/handleLogout() cancel it for good.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _handleTick();
    });
    await _sessionStore.clear();
  }

  /// Stops any active session during app exit (close button, SIGTERM from
  /// `shutdown`, logout). Network may already be gone when the OS is shutting
  /// down, so the local state and the persisted snapshot are cleared first and
  /// the elapsed time is enqueued for offline sync; only then is a best-effort
  /// network stop attempted, and when it succeeds the offline entry is removed
  /// so the session is not counted twice.
  Future<void> stopStudyBeforeExit() async {
    _ticker?.cancel();

    final now = DateTime.now();
    final startAt = state.sessionStartAt;
    final subject = state.currentSubject;
    int elapsed = state.sessionElapsedMs - state.lastSyncedSessionElapsedMs;
    if (elapsed <= 0 && startAt != null) {
      elapsed = now.difference(startAt).inMilliseconds;
    }

    final hasActiveSession = state.isRunning ||
        (startAt != null && !state.isPaused) ||
        elapsed > 0;

    if (hasActiveSession && subject != null && elapsed > 0) {
      final safeElapsed = elapsed > 0 ? elapsed : 0;
      final effectiveStart =
          startAt ?? now.subtract(Duration(milliseconds: safeElapsed));
      final stopAt = effectiveStart.add(Duration(milliseconds: safeElapsed));

      // Local-first: clear the snapshot so a kill right after this cannot
      // resurrect the session, and keep the time via the offline queue.
      _accumulatedSessionMs = 0;
      _accumulatedRestMs = 0;
      _segmentStartRemainingMs = 0;
      state = state.copyWith(
        isRunning: false,
        isPaused: false,
        sessionElapsedMs: 0,
        lastSyncedSessionElapsedMs: 0,
        sessionRestMs: 0,
        sessionStartAt: null,
        restStartAt: null,
        pomodoroPhase: PomodoroPhase.focus,
        pomodoroRemainingMs: state.pomodoroFocusMinutes * 60 * 1000,
      );
      await _sessionStore.clear();
      final offlineId = await _offlineSyncRepository?.enqueueSession(
        subjectId: subject.id,
        subjectTitle: subject.title,
        startAt: effectiveStart,
        stopAt: stopAt,
        studyMs: safeElapsed,
      );

      // Best-effort network stop; on success drop the queued copy.
      try {
        final res = await _timerRepository
            .stopStudy(
              subjectTitle: subject.title,
              subjectId: subject.id,
              startAt: effectiveStart,
              stopAt: stopAt,
              studyMs: safeElapsed,
            )
            .timeout(const Duration(seconds: 3), onTimeout: () => null);
        if (res != null && offlineId != null) {
          await _offlineSyncRepository?.removeSession(offlineId);
        }
      } catch (_) {}
    } else {
      // Nothing to save; still make sure no snapshot resurrects a session.
      await _sessionStore.clear();
    }

    _ensureReconcileTimer();
  }

  Future<void> stopStudy() async {
    _ticker?.cancel();

    if (state.isRunning ||
        (state.sessionStartAt != null && !state.isPaused) ||
        (state.sessionElapsedMs - state.lastSyncedSessionElapsedMs) > 0) {
      await _syncCompletedFocusSession();
    }

    _accumulatedSessionMs = 0;
    _accumulatedRestMs = 0;
    _segmentStartRemainingMs = 0;

    int initialRemaining = state.pomodoroFocusMinutes * 60 * 1000;
    state = state.copyWith(
      isRunning: false,
      isPaused: false,
      sessionElapsedMs: 0,
      lastSyncedSessionElapsedMs: 0,
      sessionRestMs: 0,
      sessionStartAt: null,
      restStartAt: null,
      pomodoroPhase: PomodoroPhase.focus,
      pomodoroRemainingMs: initialRemaining,
    );
    await _sessionStore.clear();
    // A session may still be open on the phone; keep polling so it is picked
    // up. The poll itself does nothing while neither side is studying.
    _ensureReconcileTimer();
  }

  Future<bool> logManualStudy({
    required int subjectId,
    required String subjectTitle,
    required DateTime startAt,
    required DateTime stopAt,
  }) async {
    try {
      final res = await _timerRepository.logManualStudy(
        subjectId: subjectId,
        subjectTitle: subjectTitle,
        startAt: startAt,
        stopAt: stopAt,
      );

      if (res != null) {
        final elapsed = stopAt.difference(startAt).inMilliseconds;
        final dl = res['dl'] as Map<String, dynamic>?;
        final serverTotalMs = safeInt(dl?['sm'] ?? dl?['tp']);

        final updatedSubjects = state.subjects.map((s) {
          if (s.id == subjectId) {
            return s.copyWith(studyMs: s.studyMs + elapsed);
          }
          return s;
        }).toList();

        state = state.copyWith(
          subjects: updatedSubjects,
          todayTotalMs: serverTotalMs > 0 ? serverTotalMs : state.todayTotalMs + elapsed,
          currentSubject: state.currentSubject?.id == subjectId
              ? state.currentSubject!.copyWith(studyMs: state.currentSubject!.studyMs + elapsed)
              : state.currentSubject,
        );
        return true;
      }
    } on ApiException {
      // The server refused the manual log (validation, overlap, auth): do not
      // claim success and do not queue it toward /study/stop, which is a
      // different endpoint and would keep rejecting it forever.
      return false;
    } catch (_) {
      // Only transport failures fall through here: keep the session offline
      // so it syncs (via a retried stop) once the network is back.
      await _offlineSyncRepository?.enqueueSession(
        subjectId: subjectId,
        subjectTitle: subjectTitle,
        startAt: startAt,
        stopAt: stopAt,
        studyMs: stopAt.difference(startAt).inMilliseconds,
      );
      return true;
    }
    return false;
  }

  Future<SubjectModel?> createSubject(String title, int colorInt) async {
    try {
      final newSubject = await _subjectRepository.createSubject(
        title: title,
        colorInt: colorInt,
      );
      final updatedList = [...state.subjects, newSubject];
      state = state.copyWith(
        subjects: updatedList,
        currentSubject: newSubject,
      );
      return newSubject;
    } catch (_) {
      final newSubject = SubjectModel(
        id: DateTime.now().millisecondsSinceEpoch,
        title: title,
        colorInt: colorInt,
      );
      final updatedList = [...state.subjects, newSubject];
      state = state.copyWith(
        subjects: updatedList,
        currentSubject: newSubject,
      );
      return newSubject;
    }
  }

  Future<void> deleteSubject(int subjectId) async {
    final updatedList = state.subjects.where((s) => s.id != subjectId).toList();
    final newCurrent = updatedList.isNotEmpty ? updatedList.first : null;

    state = state.copyWith(
      subjects: updatedList,
      currentSubject: state.currentSubject?.id == subjectId ? newCurrent : state.currentSubject,
    );

    try {
      await _subjectRepository.deleteSubject(subjectId);
    } catch (_) {}
  }

  Future<void> updateSubject(SubjectModel subject) async {
    final updatedList = state.subjects.map((s) => s.id == subject.id ? subject : s).toList();
    final newCurrent = state.currentSubject?.id == subject.id ? subject : state.currentSubject;

    state = state.copyWith(
      subjects: updatedList,
      currentSubject: newCurrent,
    );

    try {
      await _subjectRepository.updateSubject(subject);
    } catch (_) {}
  }

  Future<void> archiveSubject(int subjectId, bool isArchived) async {
    final updatedList = state.subjects.map((s) {
      if (s.id == subjectId) {
        return s.copyWith(isArchived: isArchived);
      }
      return s;
    }).toList();

    final activeList = updatedList.where((s) => !s.isArchived).toList();
    final newCurrent = (state.currentSubject?.id == subjectId && isArchived)
        ? (activeList.isNotEmpty ? activeList.first : null)
        : (state.currentSubject ?? (activeList.isNotEmpty ? activeList.first : null));

    state = state.copyWith(
      subjects: updatedList,
      currentSubject: newCurrent,
    );

    try {
      await _subjectRepository.archiveSubject(subjectId, isArchived);
    } catch (_) {}
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _dayResetTimer?.cancel();
    _reconcileTimer?.cancel();
    super.dispose();
  }
}

final timerNotifierProvider =
    StateNotifierProvider<TimerNotifier, TimerState>((ref) {
  final timerRepo = ref.watch(timerRepositoryProvider);
  final subjectRepo = ref.watch(subjectRepositoryProvider);
  final offlineSyncRepo = ref.watch(offlineSyncRepositoryProvider);
  final sessionStore = ref.watch(timerSessionStoreProvider);
  final initialUser = ref.read(authStateProvider).user;
  final settings = ref.read(settingsNotifierProvider);
  final dayResetHour = settings.dayResetHour;
  final initialTranslation = ref.read(appTranslationProvider);

  final notifier = TimerNotifier(
    timerRepository: timerRepo,
    subjectRepository: subjectRepo,
    offlineSyncRepository: offlineSyncRepo,
    sessionStore: sessionStore,
    userStudiconId: initialUser?.studiconId ?? -1,
    dayResetHour: dayResetHour,
    gmtOffset: settings.selectedCountry.gmtOffsetDuration ??
        DateTime.now().timeZoneOffset,
    initialSubjectTitle: initialTranslation.tr('initial_subject', fallback: trMsg('initial_subject', fallback: 'Matéria Inicial')),
    language: settings.selectedLanguage,
    timezone: settings.selectedCountry.timezone,
  );

  // Daily logs are resolved with the country timezone, so keep it in sync when
  // the user changes region without recreating the running timer.
  ref.listen(settingsNotifierProvider, (prev, next) {
    if (prev?.selectedLanguage != next.selectedLanguage ||
        prev?.selectedCountry != next.selectedCountry) {
      notifier.setLocale(
        language: next.selectedLanguage,
        timezone: next.selectedCountry.timezone,
        gmtOffset: next.selectedCountry.gmtOffsetDuration ??
            DateTime.now().timeZoneOffset,
      );
    }
  });

  // Dynamically update day reset hour without disposing TimerNotifier
  ref.listen<int>(settingsNotifierProvider.select((s) => s.dayResetHour), (prev, next) {
    if (next != prev) {
      notifier.setDayResetHour(next);
    }
  });

  // Dynamically update studicon when user equips/changes avatar without resetting running timer
  ref.listen<int?>(authStateProvider.select((s) => s.user?.studiconId), (prev, next) {
    if (next != null && next != prev) {
      notifier.updateStudiconId(next);
    }
  });

  // Cleanly handle user logout
  ref.listen<bool>(authStateProvider.select((s) => s.isAuthenticated), (prev, next) {
    if (prev == true && next == false) {
      notifier.handleLogout();
    }
  });

  return notifier;
});
