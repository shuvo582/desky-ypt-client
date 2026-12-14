import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/offline_session_model.dart';
import 'timer_repository.dart';
import '../../core/localization/app_translation.dart';

class SyncResult {
  final int totalSynced;
  final int totalFailed;
  final int remaining;

  const SyncResult({
    required this.totalSynced,
    required this.totalFailed,
    required this.remaining,
  });
}

class OfflineSyncRepository {
  static const String _storageKey = 'desky_offline_study_sessions';

  /// A session the server permanently rejects is dropped after this many
  /// attempts instead of being re-posted on every flush forever.
  static const int maxRetryCount = 5;
  final TimerRepository _timerRepository;
  final SharedPreferences? _prefs;

  OfflineSyncRepository({
    required TimerRepository timerRepository,
    SharedPreferences? prefs,
  })  : _timerRepository = timerRepository,
        _prefs = prefs;

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ?? await SharedPreferences.getInstance();
  }

  Future<List<OfflineSessionModel>> getPendingSessions() async {
    try {
      final prefs = await _getPrefs();
      final rawList = prefs.getStringList(_storageKey) ?? [];
      return rawList
          .map((item) => OfflineSessionModel.fromJson(jsonDecode(item) as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<String> enqueueSession({
    required int subjectId,
    required String subjectTitle,
    required DateTime startAt,
    required DateTime stopAt,
    required int studyMs,
  }) async {
    final prefs = await _getPrefs();
    final currentList = await getPendingSessions();

    // A stop already queued (e.g. the response of an earlier stop was lost and
    // a retry re-enqueued it) must not be counted twice once it finally syncs.
    for (final s in currentList) {
      if (s.subjectId == subjectId &&
          s.startAt.millisecondsSinceEpoch == startAt.millisecondsSinceEpoch &&
          s.stopAt.millisecondsSinceEpoch == stopAt.millisecondsSinceEpoch) {
        return s.id;
      }
    }

    final id = '${DateTime.now().millisecondsSinceEpoch}_$subjectId';
    final newSession = OfflineSessionModel(
      id: id,
      subjectId: subjectId,
      subjectTitle: subjectTitle,
      startAt: startAt,
      stopAt: stopAt,
      studyMs: studyMs,
      createdAt: DateTime.now(),
    );

    final updated = [...currentList, newSession];
    final stringList = updated.map((s) => jsonEncode(s.toJson())).toList();
    await prefs.setStringList(_storageKey, stringList);
    return id;
  }

  Future<void> removeSession(String id) async {
    final prefs = await _getPrefs();
    final currentList = await getPendingSessions();
    final updated = currentList.where((s) => s.id != id).toList();
    final stringList = updated.map((s) => jsonEncode(s.toJson())).toList();
    await prefs.setStringList(_storageKey, stringList);
  }

  Future<SyncResult> syncAllPending() async {
    final pending = await getPendingSessions();
    if (pending.isEmpty) {
      return const SyncResult(totalSynced: 0, totalFailed: 0, remaining: 0);
    }

    // Collapse duplicates that may have accumulated before enqueue-dedupe
    // existed; the same session posted twice would double-count study time.
    final seen = <String>{};
    final sessions = <OfflineSessionModel>[];
    for (final s in pending) {
      final key = '${s.subjectId}_${s.startAt.millisecondsSinceEpoch}'
          '_${s.stopAt.millisecondsSinceEpoch}_${s.studyMs}';
      if (seen.add(key)) sessions.add(s);
    }

    int synced = 0;
    int failed = 0;
    final List<OfflineSessionModel> remainingList = [];

    for (final session in sessions) {
      try {
        final res = await _timerRepository.stopStudy(
          subjectTitle: session.subjectTitle,
          subjectId: session.subjectId,
          startAt: session.startAt,
          stopAt: session.stopAt,
          studyMs: session.studyMs,
        );

        if (res != null) {
          synced++;
        } else {
          failed++;
          _retryOrDrop(session, remainingList,
              trMsg('sync_server_rejected', fallback: 'Servidor rejeitou sessão'));
        }
      } catch (e) {
        failed++;
        _retryOrDrop(session, remainingList, e.toString());
      }
    }

    final prefs = await _getPrefs();
    final stringList = remainingList.map((s) => jsonEncode(s.toJson())).toList();
    await prefs.setStringList(_storageKey, stringList);

    return SyncResult(
      totalSynced: synced,
      totalFailed: failed,
      remaining: remainingList.length,
    );
  }

  /// Re-queues a failed session until [maxRetryCount], then drops it so a
  /// permanently rejected session does not block (or duplicate) future syncs.
  void _retryOrDrop(
    OfflineSessionModel session,
    List<OfflineSessionModel> remaining,
    String error,
  ) {
    final nextRetry = session.retryCount + 1;
    if (nextRetry > maxRetryCount) return;
    remaining.add(session.copyWith(
      retryCount: nextRetry,
      lastError: error,
    ));
  }

  Future<void> clearQueue() async {
    final prefs = await _getPrefs();
    await prefs.remove(_storageKey);
  }
}
