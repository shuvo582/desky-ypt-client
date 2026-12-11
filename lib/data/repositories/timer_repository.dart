import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/constants/api_constants.dart';
import '../../core/utils/study_date_helper.dart';
import '../../core/utils/study_day_helper.dart';
import '../../core/localization/app_translation.dart';

class TimerSessionStatus {
  const TimerSessionStatus({this.isStudying, this.startAt, this.stopAt});

  final bool? isStudying;
  final DateTime? startAt;
  final DateTime? stopAt;
}

class TimerRepository {
  final ApiClient _apiClient;

  TimerRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Reads the account-wide study session from `/user/v2/reload/info`.
  ///
  /// The captured contract exposes the authoritative profile flag `p.is`
  /// together with `p.st` / `p.sp` and today's `dl`. `/logs/day` does not
  /// always move `dl.sp` after a stop made on another device, so the phone's
  /// stop could be invisible there; `p.is` is what the official client trusts.
  Future<TimerSessionStatus?> fetchSessionStatus({
    String language = ApiConstants.defaultLanguage,
    String timezone = ApiConstants.defaultTimezone,
    int version = ApiConstants.defaultVersion,
  }) async {
    try {
      final response = await _apiClient.post(
        ApiConstants.reloadInfo,
        data: {
          'pv': 0,
          'version': version,
          'language': language,
          'timezone': timezone,
          'deviceModel': ApiConstants.defaultDeviceModel,
          'cd': {
            'su': null,
            'sbu': null,
            'cu': null,
            'eu': null,
            'du': null,
            'tu': null,
          },
        },
      );
      final data = response.data;
      if (data is! Map) return null;
      final profile = data['p'] is Map
          ? Map<String, dynamic>.from(data['p'] as Map)
          : null;
      final dl = data['dl'] is Map
          ? Map<String, dynamic>.from(data['dl'] as Map)
          : null;
      final source = profile ?? dl;
      if (source == null) return null;

      final rawIs = source['is'];
      final isStudying = rawIs is bool ? rawIs : null;
      final startAt = _parseIsoInstant(source['st'] ?? dl?['st']);
      final stopAt = _parseIsoInstant(source['sp'] ?? dl?['sp']);
      if (isStudying == null && startAt == null) return null;
      return TimerSessionStatus(
        isStudying: isStudying,
        startAt: startAt,
        stopAt: stopAt,
      );
    } catch (_) {
      return null;
    }
  }

  DateTime? _parseIsoInstant(dynamic raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim())?.toLocal();
  }

  Future<bool> startStudy({
    required String subjectTitle,
    required int subjectId,
    required DateTime startAt,
    int? taskId,
  }) async {
    final response = await _apiClient.post(
      ApiConstants.studyStart,
      data: {
        'subject': subjectTitle,
        'subject_id': subjectId,
        'deviceModel': ApiConstants.defaultDeviceModel,
        'taskId': taskId,
      },
    );

    final data = response.data as Map<String, dynamic>;
    return data['s'] == true;
  }

  Future<Map<String, dynamic>?> stopStudy({
    required String subjectTitle,
    required int subjectId,
    required DateTime stopAt,
    required int studyMs,
    required DateTime startAt,
  }) async {
    final response = await _apiClient.post(
      ApiConstants.studyStop,
      data: {
        'subject': subjectTitle,
        'subject_id': subjectId,
        'startedAt': startAt.millisecondsSinceEpoch,
        'study_ms': studyMs,
        'deviceModel': ApiConstants.defaultDeviceModel,
      },
    );

    final data = response.data;
    if (data is Map<String, dynamic> && data['s'] == true) {
      return data;
    }
    return null;
  }

  Future<bool> recordRest({
    required DateTime startAt,
    required DateTime stopAt,
    required int restMs,
    String deviceModel = ApiConstants.defaultDeviceModel,
  }) async {
    try {
      final response = await _apiClient.post(
        ApiConstants.studyBreak,
        data: {
          'startedAt': startAt.millisecondsSinceEpoch,
          'stopAt': stopAt.millisecondsSinceEpoch,
          'rest_ms': restMs,
          'deviceModel': deviceModel,
        },
      );
      final data = response.data;
      return data is Map<String, dynamic> && data['s'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> logManualStudy({
    required int subjectId,
    required String subjectTitle,
    required DateTime startAt,
    required DateTime stopAt,
    String language = ApiConstants.defaultLanguage,
    String deviceModel = ApiConstants.defaultDeviceModel,
  }) async {
    final studyMs = stopAt.difference(startAt).inMilliseconds;
    if (studyMs <= 0) {
      throw ApiException(trMsg('timer_invalid_interval', fallback: 'O horário de término deve ser posterior ao início'));
    }

    final response = await _apiClient.post(
      '/logs/v2/study/manual',
      data: {
        'subject_id': subjectId,
        'subject': subjectTitle,
        'startedAt': startAt.millisecondsSinceEpoch,
        'stopAt': stopAt.millisecondsSinceEpoch,
        'study_ms': studyMs,
        'deviceModel': deviceModel,
        'language': language,
      },
    );

    final data = response.data;
    if (data is Map<String, dynamic> && data['s'] == true) {
      return data;
    }
    if (data is Map<String, dynamic> && data['m'] != null) {
      throw ApiException(data['m'].toString());
    }
    throw ApiException(trMsg('timer_manual_log_failed', fallback: 'Falha ao registrar estudo manual'));
  }

  Future<Map<String, dynamic>?> fetchDailyLog(
    DateTime date, {
    Duration? gmtOffset,
    int resetHour = StudyDayHelper.defaultResetHour,
  }) async {
    try {
      final dateStr = gmtOffset == null
          ? StudyDateHelper.getStudyDateString(date, resetHour)
          : StudyDayHelper.studyDateYmd(
              date,
              gmtOffset: gmtOffset,
              resetHour: resetHour,
            );
      final response = await _apiClient.get('/logs/day?date=$dateStr');
      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        return data;
      }
    } catch (_) {}
    return null;
  }

  /// Reads the server clock.
  ///
  /// The live endpoint answers `{"s": true, "t": 1795226620479}`: the
  /// timestamp travels under the compact key `t`, not `timestamp`, so the
  /// previous implementation silently always fell back to the local clock.
  Future<DateTime> syncTime() async {
    try {
      final response = await _apiClient.get(ApiConstants.timeSync);
      final data = response.data;
      if (data is Map<String, dynamic>) {
        final raw = data['t'] ?? data['timestamp'];
        if (raw is num) {
          return DateTime.fromMillisecondsSinceEpoch(raw.toInt());
        }
        if (raw is String) {
          final parsed = int.tryParse(raw);
          if (parsed != null) {
            return DateTime.fromMillisecondsSinceEpoch(parsed);
          }
        }
      }
    } catch (_) {}
    return DateTime.now();
  }
}
