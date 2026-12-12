# Pending Changelog

Entries staged here are moved into `CHANGELOG.md` under `## [Unreleased]`
during development and into a numbered section when a release is cut (see the
release checklist in `CHANGELOG.md`). **This file is tracked in git.**

Add new entries below the appropriate heading.

## Added

## Added

- While a session is running (or paused), the timer screen now shows the
  phone app's live group card: joined group name, how many members are
  studying, and each member's today time in a grid. Tapping it opens the
  full group screen. Hidden entirely when you have no joined group.
- New default "YPT Classic" theme matching the phone app's colors
  (#121212 background, #1C1C1C panels, #FF6A1F orange accents) — available in
  Settings > Appearance; previously chosen themes are kept.

## Fixed

- Region now comes from the account profile instead of a hardcoded Brazil
  default, and a manual region change is persisted before the dialog closes,
  so it survives a restart. Bangladesh is available offline and a late
  settings load can no longer undo a pick. The country is read from the
  splash/auth payload on sign-in, sign-up and session restore, so the first
  launch after login already shows the account region.
- Timer reconciliation now reads the account-wide session from
  `/user/v2/reload/info` (`p.is` / `p.st` / `p.sp`) and polls every 5 s while
  running, so a stop made on the phone stops the desktop timer even when
  `/logs/day` keeps a stale `dl.sp`.
- Group members using Allowed Apps no longer appear as paused/resting; `dl.ia`
  is not a pause flag. Member study state refreshes every 10 s.
- Removed the Leave Group action from the desktop client (phone-only feature).

## Known Limitations

- The official phone app does not poll, so a stop made on Desky may leave the
  phone counting until it next syncs ("already stopped on device …").

- Flashcards now work offline: the YPT `/card/*` REST routes answer 404, so
  decks, cards and reviews fall back to a local persistent store.
- PDF reader no longer reloads/re-lays out the document on every page change;
  page tracking moved to a `ValueNotifier`, fixing slow scrolling.
- Merged upstream Desky 1.2.2 (Theme Studio with its master flag off, light and
  system themes, planner/D-Day and timetable fixes, degraded-start single
  instance).

## Changed
