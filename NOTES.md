# NOTES

## Release 1.3.0 (fork) — 2026-12-12
- Version bumped to `1.3.0+23` (pubspec.yaml, app_constants.dart,
  windows/installer/desky_setup.iss, msix_version). Fork is now ahead of
  upstream `v1.2.3`, so the in-app "update available" prompt (which reads
  `huneyoliv/desky` releases) no longer fires.
- WARNING: the in-app update button downloads the OFFICIAL `huneyoliv/desky`
  .deb and installing it WIPES all fork features. Updater target intentionally
  left as `huneyoliv/desky`; install only the fork CI artifact
  (`desky-linux-compat`), never the in-app button.
- Merged `upstream/fix/issue5-group-nudge-audit` (notification-bell polling
  hardening: no overlap, coalesced trailing refresh, mounted-guarded) + audit docs.
- Removed two tracked build artifacts that blocked the push (>100 MB):
  `YPT+-+Study+Timer+&+Tracker_810.1.30_APKPure.xapk` and
  `desky-linux-compat.zip`; added `*.zip`/`*.xapk` to `.gitignore`.

## Branch: feat/linux-lowend-compat (low-end CPU compat)

### Build & test loop (no local builds — AGENTS rule)
- CI: `.github/workflows/linux-compat.yml` -> `desky-linux-compat` .deb
  (x86-64-v2, strips v3 note + symbols; wrapper sets LD_LIBRARY_PATH).
- Install: `gh run download <id> -n desky-linux-compat` then
  `sudo apt install ./desky-linux-compat-x64.deb`; run `/usr/bin/desky`.
- Static analysis: no Dart/Flutter SDK on this host, so `dart analyze` could
  NOT run locally. Trust CI. Never build/test locally.

### Env gotcha
- Tool shell uid 1000 (shuvo). Some files were root-owned; re-chown'd.
- gh/git push: `sudo -u shuvo env HOME=/home/shuvo PATH=... gh ...` if keyring
  is unreadable from a root-run shell.

### Phone sync fix (timer)
- `TimerNotifier.reconcileWithServer` now prefers `TimerRepository.
  fetchSessionStatus` (`/user/v2/reload/info`, profile `p.is`/`p.st`/`p.sp`);
  `fetchDailyLog` is only the fallback. `p.is=false` after a poll observed the
  session running stops the desktop timer, even when `dl.sp` is stale.
- Reconcile ticks every 5 s while running (20 s idle, 60 s idle totals) and on
  window focus (`main.dart:onWindowFocus`). `_serverConfirmedSession` now turns
  true only when a poll observes the session running, so start-up lag cannot
  stop a fresh local start.
- Known limit: the official phone app does not poll; a stop made on Desky can
  leave the phone counting until it next syncs ("already stopped on device").

### Bug fixes (REA audit; `touch report.md`)
- timer_notifier.dart: reconcileWithServer/loadSubjects catch blocks now
  debugPrint (were silent). `_handleTick` guards `!mounted`. Dropped dead
  paused-rest +1000ms/tick fallback (M4) — rest is wall-clock via restStartAt.
- timer_screen.dart: notifier via `ref.watch(...notifier)` not `ref.read` (M5).
  Custom-video no longer also paints the custom image layer (M6).
- main.dart: `_handleAppExit` early-returns if `!mounted` (stale notifier).
- sidebar_nav.dart: unread dot defaults false while loading (was false dot).
- group_detail_screen.dart: Leave Group button/method removed (phone-only);
  member poll 30 s -> 10 s.
- group_member_model.dart: `isPaused` no longer reads `dl.ia` (it is false for
  running sessions incl. Allowed Apps); uses `dl.ip`/`isPaused` only.

### Upstream 1.2.2 merge
- Merged `v1.2.2` into this branch (conflict only in sidebar_nav unread dot;
  kept fork's no-false-dot fix). Version is 1.2.2+21.
- Brings Theme Studio/custom themes (feature-flagged off), light/system themes,
  single-instance degraded start, planner/D-Day, timetable, timeline.

### Flashcards + PDF (this fork)
- `lib/data/repositories/flashcard_repository.dart`: YPT `/card/*` routes 404
  live, so every operation now falls back to a local SharedPreferences store
  (`local_flashcard_decks_v1` / `local_flashcard_cards_v1`). REST is still tried
  first. Decks/cards/reviews survive restarts and work offline.
- `lib/features/smartbook/smartbook_screen.dart`: cache the `File` once and move
  page number to a `ValueNotifier`, so `onPageChanged` no longer rebuilds the
  `SfPdfViewer` (was reloading the document and making scrolling crawl).

### Region shows Brazil (this fork)
- Root cause: `selected_country_id` was never saved, and `defaultCountry` was
  hardcoded BR while the profile carries `coid/cott/cod/cotz/g`.
- `lib/data/models/user_model.dart`: parses and round-trips profile country.
- `lib/data/repositories/settings_repository.dart`:
  `getSavedCountryOrNull()`/`hasSavedCountry()`; Bangladesh (id 47) added to
  `defaultFallbackCountries`.
- `lib/features/settings/settings_notifier.dart`: `init()` no longer overwrites
  an explicit pick; `selectCountry()` persists before UI; new
  `adoptProfileCountry()`.
- `lib/main.dart`: authenticated listener adopts the profile country when no
  local choice exists.
- `lib/features/settings/widgets/select_country_dialog.dart`: captures
  navigator/messenger, awaits save, then closes (no dead-context SnackBar).
- `lib/data/repositories/auth_repository.dart`: sign-in, sign-up and
  `tryRestoreSession` merge `coid/cott/cod/cotz/g` from the splash payload
  into the user and cached profile, so adoption has data after login.
- `adoptProfileCountry` resolves a missing timezone from
  `defaultFallbackCountries` (id, then code) before the BR default.
- unit tests: `test/data/auth_repository_test.dart` (splash country merge +
  cached profile), `test/unit/settings_notifier_test.dart` (adopt + timezone
  fallback), `test/unit/settings_repository_test.dart`.

### YPT Classic theme (this fork)
- `lib/core/theme/theme_palette.dart`: new `yptClassic` preset (bg #121212,
  surface #1C1C1C, orange #FF6A1F, YPT heatmap ramp); first in `presets` and
  the `fromId`/extension fallback default, so the app boots with the phone
  app's look. Colors taken from `Original-phone-app-screenshots/` mockups;
  the APK (`resources.arsc`) holds no app color values (pure Flutter).
- `lib/features/settings/theme_notifier.dart`: `_darkThemeId` default is now
  `ypt_classic`. Users who picked a theme explicitly keep it.
- `lib/core/utils/color_utils.dart`: missing-subject-color fallback is now the
  YPT orange instead of lilac.
- tests updated: `theme_palette_test.dart`, `theme_notifier_custom_test.dart`,
  `theme_propagation_complete_test.dart` (10 presets, ypt_classic default).

### Shutdown stops timer (2026-12-13)
- Bug: `sudo shutdown -h X` sent SIGTERM, `_handleAppExit` ran but its network
  `stopStudy()` timed out/failed (network already down) and `exit(0)` killed it
  before `_sessionStore.clear()` — the persisted snapshot resurrected the
  running timer on reboot.
- Fix: `TimerNotifier.stopStudyBeforeExit()` (timer_notifier.dart): local-first
  — clears snapshot + resets state, enqueues the session into
  OfflineSyncRepository, then best-effort network stop (3 s); on success the
  queued offline entry is removed (no double count). main.dart `_handleAppExit`
  calls it with a 6 s timeout; all exit paths (X, SIGTERM, SIGINT,
  didRequestAppExit) funnel through it. Crash-restore behavior unchanged.
- offline_sync_repository.dart: `enqueueSession` now returns the session id.

### Shutdown/battery hardening (2026-12-13)
- Ghost-timer fix: `_bootstrap` (timer_notifier.dart) flushes the offline
  queue BEFORE the first reconcile, so a shutdown-queued stop closes the
  server session and the stale one is never adopted. `syncNow`
  (offline_sync_notifier.dart) now calls `stopIfMatchesOfflineSync`
  (timer_notifier.dart) after a successful flush: kills a running timer that
  started before the synced stop instant; fresh post-reboot timers survive.
- Battery watchdog (main.dart `_startBatteryWatchdog`): 60 s poll of
  /sys/class/power_supply/BAT*; at <=50% Discharging with an active timer,
  clean-exits via `_handleAppExit` (session synced, network still up). No
  battery / AC / Full = no-op. Skips when idle.
- Shutdown PC button REMOVED (2026-12-13, user request); power_actions.dart
  deleted. Replaced by a schedule-close sleep timer (all platforms):
  schedule_close_notifier.dart (StateNotifier, 1 s ticker, `schedule(Duration)`
  / `cancel()`, fires main.dart `_handleAppExit` via `setExitCallback` wired
  in initState — close = timer synced + app exit, PC stays on) +
  widgets/schedule_close_dialog.dart (15/30/45/60 chips or custom minutes,
  live countdown, cancel/reschedule). Header icon: nightlight + "Nm" badge
  while scheduled (timer_screen.dart `_buildScheduleCloseButton`).
- Offline stop + auto-sync: pressing STOP offline still enqueues (unchanged);
  NEW: reconcileWithServer (timer_notifier.dart) flushes the offline queue
  when a poll succeeds while idle, so queued sessions sync as soon as Wi-Fi
  returns — no manual sync or reboot needed.
- System watcher (linux/desky-shutdown-watch.sh + .service, CI-packaged):
  systemd service polls /run/systemd/shutdown/scheduled every 5 s; <=60 s
  left -> SIGTERM Desky (clean sync), SIGKILL after 20 s grace. postinst
  enables it best-effort.
- App started at 40% + timer started: runs fine; the watchdog only fires when
  battery is Discharging AND <=50% while the timer is active — it will close
  the app cleanly (synced) about a minute into the session, snackbar warns
  first. Stop the timer to keep using the app on battery.

### Key files
- `lib/features/timer/timer_notifier.dart` — timer/reconcile logic.
- `lib/features/timer/timer_screen.dart` — timer UI + backgrounds.
- `lib/features/settings/settings_notifier.dart` — region persistence.
- `lib/shared/widgets/sidebar_nav.dart`, `lib/main.dart` — shell/lifecycle.

### Verified on Linux .deb (2026-12-12)
- CI artifact installed/launched; Profile > Region = Bangladesh (BD),
  Timezone Asia/Dhaka (GMT+6); a manual change prompts the account password.

### Next
- Confirm a password-confirmed region change survives an app restart.
- CI: theme tests (ypt_classic default, 10 presets) — no local compile on
  this machine.

### Schedule-counter-stop sleep timer (2026-12-13, user request)
- User clarified: "schedule timer off of the counter" = auto-STOP the study
  counter after N minutes, app stays open (not the previous app-close timer).
- schedule_close_notifier.dart: callback is now Future<void>; fires the stop
  path only. timer_screen.dart build() wires it to `notifier.stopStudy` each
  build (main.dart wiring removed + import dropped). Dialog/tooltip/strings
  reworded to "counter stop". Header nightlight + minutes badge unchanged.
- CI fixes: test/features/timer/timer_app_exit_test.dart mock
  `enqueueSession` now returns `Future<String>` (matches offline_sync_
  repository.dart change); removed unused `app_colors.dart` import in
  schedule_close_dialog.dart (flutter analyze failures on run 49080813019).
- Removed two more unnecessary imports CI flagged (timer_screen theme_palette,
  schedule_close_dialog dart:ui). Remaining 9 test failures are pre-existing
  (identical set on run 48969936796, a day before any of this work): theme
  contrast, country ids, sidebar solid colors, calendar day, subject dialogs.
- Version bumped 1.3.0+23 -> 1.3.0+24 (pubspec.yaml, app_constants.dart
  buildNumber) so apt upgrades the rebuilt .deb over the installed +23.

### Sync correctness audit fixes (2026-12-14)
- group_detail_screen.dart: `_loadMembersSilently` / `_loadGroupRanksSilently`
  and member_sheet.dart `_loadWeekly` now pass the selected country id instead
  of the API default 23, so a non-KR account (e.g. Bangladesh id 47) fetches
  members/ranks for its own country.
- timer_notifier.dart `logManualStudy`: `on ApiException` returns false (no
  false-success SnackBar) and never queues toward `/study/stop`; only
  transport errors are offline-queued.
- offline_sync_repository.dart: enqueue dedupes by (subjectId,startAt,stopAt);
  `syncAllPending` dedupes before posting and drops a session after
  5 failed retries (`maxRetryCount`) instead of retrying forever.
- api_client.dart: `validateStatus` now rejects 401/403 so an expired JWT throws
  (routed into existing offline/reconcile catches) instead of silently returning
  null and stalling sync.

### Rebrand: "Desky" -> "YPT Linux" + glossy app icon (2026-12-14)
- User-facing app name changed to "YPT Linux": app_constants.dart `appName`,
  main.dart (window title + MaterialApp title + AppTitleBar), app_title_bar.dart
  default, login_screen brand text, discord_rpc_service labels, linux
  runner window title, pubspec description, and the .deb desktop entry
  (`Name=YPT Linux`, Maintainer/Description). The Debian package + binary stay
  `desky` (and the systemd service `desky-shutdown-watch`) so the existing
  install/upgrade path is preserved.
- `assets/icons/icon.png` + `assets/icons/splash_logo.png` replaced with the
  glossy blue "Play" icon the user supplied (512x512). Old lilac Desky logo is
  gone from the app bundle (root `logo.png` is unused/untracked-in-repo).

### App icon from supplied logo.png (2026-12-14)
- User confirmed root `logo.png` (1024x1024, RGBA, tracked) is the intended
  logo. Regenerated `assets/icons/icon.png` + `splash_logo.png` with:
  `convert logo.png -trim +repage -resize 488x488 -background none
  -gravity center -extent 512x512 PNG32:<out>`.
- Result: 512x512 RGBA, artwork bbox 442x488+35+12 (even 12px margins) instead
  of the raw logo's uneven transparent padding. Login/signup, app bundle and
  the .deb pixmap (`usr/share/pixmaps/desky.png`) all use this file.
- Windows `.ico` / macOS AppIcon set NOT regenerated (no local Flutter;
  `flutter_launcher_icons` needs CI). Linux demo only, per user request.
- Demo install must NOT overwrite installed 1.3.0+24: extract the CI .deb to
  /tmp (`dpkg-deb -x`) and run its binary with bundled `lib` on
  LD_LIBRARY_PATH. Stop the installed instance first (single-instance lock).
- Fixed AGENTS.md heading typo (`#AGWNTS.MD` -> `#AGENTS.MD`).

### Taskbar icon + group study UX (2026-12-14)
- Taskbar showed the XFCE generic fallback: the window had no `_NET_WM_ICON`
  and the .desktop had no matching StartupWMClass. `linux/runner/
  my_application.cc` now sets the window/default icon from
  `<exe_dir>/data/flutter_assets/assets/icons/icon.png` (works for installed
  and /tmp demo layouts). `.deb` entries (linux-compat, release) gain
  `StartupWMClass=com.desky.desky`; archpkg corrected from `desky`.
- `group_detail_screen.dart`: Studying Now sorted by effective today's total
  (`studyMs` + running-session elapsed); bottom section renamed "All" and now
  lists every member (studying members also stay in the live top section).
  10 s member poll re-sorts; per-second live timers unchanged.
- Per-card 🔔/Shake removed; nudging is only in the member profile
  (`member_sheet.dart`) and is disabled/greyed while the member is actively
  studying (label "Studying"). Paused members remain nudge-able.
- Tests: group_nudge_test opens the profile then nudges; member_sheet_test adds
  an active-member disabled case. Version bumped 1.3.0+25 -> 1.3.0+27.
- Taskbar icon: GTK only publishes `_NET_WM_ICON` reliably after the window is
  mapped, so the icon is re-applied in `first_frame_cb` (after show).
- Next: CI -> temp /tmp demo -> verify `_NET_WM_ICON` in XFCE tasklist and the
  All/ranked group tab.

### All-section identity + lights on/off (2026-12-14)
- `group_detail_screen.dart` `_buildMemberCard(..., isAllSection:)`:
  - Studying Now (top) keeps the old behaviour: every actively studying card
    has the primary 2px box; top section is otherwise unchanged.
  - All: only the current user (`isMe`) gets the primary 2px box and primary
    name. Other studying members use the lit studicon + green dot without a
    box; resting members use `ic_user_off_s.png`; paused/custom avatars get
    `Greyed` (greyscale + dim) and muted name/status.
  - `StudiconAvatar` now receives `isStudying: isActivelyStudying` (it defaulted
    to true, which made resting members look lit).
- Approved preview: `screenshots/group-all-users-demo.html` (Current/Proposed
  toggle, not part of the build).
- Version bumped 1.3.0+27 -> 1.3.0+28 for the system-wide install.

### 1h resting clock + inactive name (2026-12-14)
- Official YPT mobile only shows the clock (`ic_user_off`) while the member's
  last stop (`dl.sp`) is within 1 h; older/no stop uses `ic_user_out`. Checked
  against the live group payload: tuktuk1807 49m (clock), COMBATANT 62m (out).
- `GroupMemberModel.lastStudyEndAt` parses `dl.sp`; `CdnResolver.
  recentlyStudiedWindow` is 1 h; `StudiconAvatar.recentlyStudied` selects
  off/out (default true elsewhere).
- `group_detail_screen.dart`: All uses the 1 h window; inactive me now has the
  same muted name as others and keeps only the primary-only box; inactive
  cards show the empty desk, "Not studied" when no study, and the today total
  otherwise.
- `member_sheet.dart`: same off/out avatar and "Last studied X ago" from
  `dl.sp`.
- Tests: group model `dl.sp` parsing; new cdn resolver asset test.
  Version 1.3.0+29.

