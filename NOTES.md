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
- `TimerNotifier` now loads subjects + reconciles on auth flip and resume;
  `_serverIsStudying` uses dl.is else st>sp instants; 20s poll whole session
  (60s idle totals). Snapshot adopted/released in <=20s. See timer_notifier.

### Bug fixes (REA audit; `touch report.md`)
- timer_notifier.dart: reconcileWithServer/loadSubjects catch blocks now
  debugPrint (were silent). `_handleTick` guards `!mounted`. Dropped dead
  paused-rest +1000ms/tick fallback (M4) — rest is wall-clock via restStartAt.
- timer_screen.dart: notifier via `ref.watch(...notifier)` not `ref.read` (M5).
  Custom-video no longer also paints the custom image layer (M6).
- main.dart: `_handleAppExit` early-returns if `!mounted` (stale notifier).
- sidebar_nav.dart: unread dot defaults false while loading (was false dot).

### Key files
- `lib/features/timer/timer_notifier.dart` — timer/reconcile logic.
- `lib/features/timer/timer_screen.dart` — timer UI + backgrounds.
- `lib/shared/widgets/sidebar_nav.dart`, `lib/main.dart` — shell/lifecycle.

### Next
- Verify CI green + real-device pass; then stage fixes in pending_changelog.md
  and commit (only when asked). Upstream RUNPATH/note fixes still candidates.
