# NOTES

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

### Key files
- `lib/features/timer/timer_notifier.dart` — timer/reconcile logic.
- `lib/features/timer/timer_screen.dart` — timer UI + backgrounds.
- `lib/shared/widgets/sidebar_nav.dart`, `lib/main.dart` — shell/lifecycle.

### Next
- Verify CI green for 1.2.2 merge + flashcard/PDF fixes; launch the .deb and
  smoke-test Flashcards (create deck/card, review) and PDF scroll. Upstream
  RUNPATH/note fixes still candidates.
