import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/country_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/settings_repository.dart';
import '../../core/theme/timer_appearance.dart';
import '../../core/utils/study_day_helper.dart';
import 'settings_state.dart';

final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) {
  return null;
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return SettingsRepository(prefs: prefs);
});

final settingsNotifierProvider =
    StateNotifierProvider<SettingsNotifier, SettingsState>((ref) {
  final repository = ref.watch(settingsRepositoryProvider);
  return SettingsNotifier(repository);
});

class SettingsNotifier extends StateNotifier<SettingsState> {
  final SettingsRepository _repository;

  /// Set as soon as the user picks a region, so a still-running [init] cannot
  /// overwrite that choice with the value it read earlier.
  bool _countryExplicit = false;

  SettingsNotifier(this._repository)
      : super(SettingsState(selectedLanguage: _repository.getInitialLanguage())) {
    init();
  }

  Future<void> init() async {
    try {
      final country = await _repository.getSavedCountryOrNull();
      final language = await _repository.getSavedLanguage();
      final manualResetHour = await _repository.getDayResetHour();
      final showRestTime = await _repository.getShowRestTime();
      final wakeNotifications = await _repository.getWakeNotifications();
      final soundEffects = await _repository.getSoundEffects();
      final blockedUsers = await _repository.getBlockedUsers();
      final discordRpc = await _repository.getDiscordRpcEnabled();
      final betaChannel = await _repository.getBetaChannel();
      final timerBackground = await _repository.getTimerBackground();
      final timerAppearance = await Future.wait<Object?>([
        _repository.getTimerBackgroundImagePath(),
        _repository.getTimerBackgroundVideoPath(),
        _repository.getTimerFont(),
      ]);
      final timerBackgroundImagePath = timerAppearance[0] as String?;
      final timerBackgroundVideoPath = timerAppearance[1] as String?;
      final timerFont = timerAppearance[2] as String;
      if (!mounted) return;
      state = state.copyWith(
        timerBackground: timerBackground,
        timerBackgroundImagePath: timerBackgroundImagePath,
        timerBackgroundVideoPath: timerBackgroundVideoPath,
        timerFont: timerFont,
      );
      final obsOverlayMode = await _repository.getObsOverlayMode();
      final classicYptLook = await _repository.getClassicYptLook();
      final classicTopTabs = await _repository.getClassicTopTabs();
      final classicUiScale = await _repository.getClassicUiScale();

      if (!mounted) return;
      // If the user already picked a region while init was awaiting, keep it.
      final keepExplicit = _countryExplicit;
      final effectiveCountry =
          keepExplicit ? state.selectedCountry : (country ?? state.selectedCountry);
      state = state.copyWith(
        selectedCountry: effectiveCountry,
        selectedLanguage: language,
        dayResetHour: keepExplicit
            ? state.dayResetHour
            : StudyDayHelper.resetHourFor(effectiveCountry, manualResetHour),
        showRestTime: showRestTime,
        wakeNotifications: wakeNotifications,
        soundEffects: soundEffects,
        blockedUsers: blockedUsers.isNotEmpty ? blockedUsers : state.blockedUsers,
        discordRpcEnabled: discordRpc,
        obsOverlayMode: obsOverlayMode,
        classicYptLook: classicYptLook,
        classicTopTabs: classicTopTabs,
        classicUiScale: classicUiScale,
        betaChannel: betaChannel,
        timerBackground: timerBackground,
        timerBackgroundImagePath: timerBackgroundImagePath,
        timerBackgroundVideoPath: timerBackgroundVideoPath,
        timerFont: timerFont,
        countryCategories: SettingsRepository.defaultFallbackCategories,
        availableCountries: SettingsRepository.defaultFallbackCountries,
      );
    } catch (_) {}
  }

  Future<void> loadCountries() async {
    state = state.copyWith(isLoadingCountries: true, errorMessage: null);
    try {
      final countries = await _repository.fetchCountries();
      if (!mounted) return;
      state = state.copyWith(
        availableCountries: countries,
        isLoadingCountries: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoadingCountries: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> loadCategories({int? countryId, String? language}) async {
    final targetCountryId = countryId ?? state.selectedCountry.id;
    final targetLang = language ?? state.selectedLanguage;

    state = state.copyWith(isLoadingCategories: true, errorMessage: null);
    try {
      final categories = await _repository.fetchCategoriesByCountry(
        countryId: targetCountryId,
        language: targetLang,
      );
      if (!mounted) return;
      state = state.copyWith(
        countryCategories: categories,
        isLoadingCategories: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoadingCategories: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> selectCountry(CountryModel country) async {
    // A manual pick always wins, including over a late-finishing init().
    _countryExplicit = true;
    final manualResetHour = await _repository.getDayResetHour();
    // Await the disk write before touching the UI: if the app is restarted
    // right after this dialog closes, the choice is already persisted.
    await _repository.saveCountry(country);
    if (!mounted) return;
    state = state.copyWith(
      selectedCountry: country,
      dayResetHour: StudyDayHelper.resetHourFor(country, manualResetHour),
    );
    await loadCategories(countryId: country.id);
  }

  /// Adopts the country stored on the account profile when the user has never
  /// chosen a region on this device. The saved preference (or an explicit
  /// pick) always wins, so this never undoes a manual change.
  Future<void> adoptProfileCountry(UserModel user) async {
    if (_countryExplicit || !user.hasCountry) return;
    if (await _repository.hasSavedCountry()) return;
    if (!mounted || _countryExplicit) return;

    final known = _fallbackCountryFor(user);
    final timezone = user.countryTimezone.isNotEmpty
        ? user.countryTimezone
        : (known?.timezone ?? SettingsRepository.defaultCountry.timezone);
    final country = CountryModel(
      id: user.countryId,
      name: user.countryName.isNotEmpty ? user.countryName : user.countryCode,
      code: user.countryCode,
      timezone: timezone,
      continent: known?.continent ?? '',
      gmtOffset: user.countryGmtOffset,
    );
    final manualResetHour = await _repository.getDayResetHour();
    await _repository.saveCountry(country);
    if (!mounted) return;
    state = state.copyWith(
      selectedCountry: country,
      dayResetHour: StudyDayHelper.resetHourFor(country, manualResetHour),
    );
    await loadCategories(countryId: country.id);
  }

  /// Known fallback entry for the account country, matched by id then code.
  CountryModel? _fallbackCountryFor(UserModel user) {
    for (final country in SettingsRepository.defaultFallbackCountries) {
      if (country.id == user.countryId) return country;
    }
    for (final country in SettingsRepository.defaultFallbackCountries) {
      if (country.code == user.countryCode) return country;
    }
    return null;
  }

  Future<void> selectLanguage(String languageCode) async {
    await _repository.saveLanguage(languageCode);
    if (!mounted) return;
    state = state.copyWith(selectedLanguage: languageCode);
    await loadCategories(language: languageCode);
  }

  Future<void> setDayResetHour(int hour) async {
    state = state.copyWith(dayResetHour: hour);
    await _repository.saveDayResetHour(hour);
  }

  Future<void> toggleShowRestTime(bool value) async {
    state = state.copyWith(showRestTime: value);
    await _repository.saveShowRestTime(value);
  }

  Future<void> toggleWakeNotifications(bool value) async {
    state = state.copyWith(wakeNotifications: value);
    await _repository.saveWakeNotifications(value);
  }

  Future<void> toggleSoundEffects(bool value) async {
    state = state.copyWith(soundEffects: value);
    await _repository.saveSoundEffects(value);
  }

  Future<void> toggleDiscordRpc(bool value) async {
    state = state.copyWith(discordRpcEnabled: value);
    await _repository.saveDiscordRpcEnabled(value);
  }

  Future<void> setTimerBackground(String value) async {
    final normalized = normalizeTimerBackground(value);
    state = state.copyWith(timerBackground: normalized);
    await _repository.saveTimerBackground(normalized);
  }

  Future<void> setTimerBackgroundImage(String path) async {
    state = state.copyWith(
      timerBackground: timerBackgroundCustomImage,
      timerBackgroundImagePath: path,
    );
    await _repository.saveTimerBackgroundImagePath(path);
    await _repository.saveTimerBackground(timerBackgroundCustomImage);
  }

  Future<void> setTimerBackgroundVideo(String path) async {
    state = state.copyWith(
      timerBackground: timerBackgroundCustomVideo,
      timerBackgroundVideoPath: path,
    );
    await _repository.saveTimerBackgroundVideoPath(path);
    await _repository.saveTimerBackground(timerBackgroundCustomVideo);
  }

  Future<void> setTimerBackgroundFallbackImage(String path) async {
    state = state.copyWith(timerBackgroundImagePath: path);
    await _repository.saveTimerBackgroundImagePath(path);
  }

  Future<void> setTimerFont(String value) async {
    final normalized = normalizeTimerFont(value);
    state = state.copyWith(timerFont: normalized);
    await _repository.saveTimerFont(normalized);
  }

  Future<void> toggleObsOverlayMode(bool value) async {
    state = state.copyWith(obsOverlayMode: value);
    await _repository.saveObsOverlayMode(value);
  }

  /// Shows the sidebar destinations as top tabs (Classic YPT layout).
  Future<void> toggleClassicTopTabs(bool value) async {
    state = state.copyWith(classicTopTabs: value);
    await _repository.saveClassicTopTabs(value);
  }

  Future<void> toggleClassicYptLook(bool value) async {
    state = state.copyWith(classicYptLook: value);
    await _repository.saveClassicYptLook(value);
  }

  static const double minUiScale = 0.7;
  static const double maxUiScale = 1.8;

  Future<void> setClassicUiScale(double value) async {
    final clamped = (value.clamp(minUiScale, maxUiScale) * 20).round() / 20;
    if (clamped == state.classicUiScale) return;
    state = state.copyWith(classicUiScale: clamped);
    await _repository.saveClassicUiScale(clamped);
  }

  /// Opts in or out of pre-release update checks.
  Future<void> toggleBetaChannel(bool value) async {
    state = state.copyWith(betaChannel: value);
    await _repository.saveBetaChannel(value);
  }

  Future<void> blockUser(String nickname) async {
    if (nickname.trim().isEmpty || state.blockedUsers.contains(nickname.trim())) return;
    final updated = [...state.blockedUsers, nickname.trim()];
    state = state.copyWith(blockedUsers: updated);
    await _repository.saveBlockedUsers(updated);
  }

  Future<void> unblockUser(String nickname) async {
    final updated = state.blockedUsers.where((u) => u != nickname).toList();
    state = state.copyWith(blockedUsers: updated);
    await _repository.saveBlockedUsers(updated);
  }
}
