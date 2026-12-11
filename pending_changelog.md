# Pending Changelog

Entries staged here are moved into `CHANGELOG.md` under `## [Unreleased]`
during development and into a numbered section when a release is cut (see the
release checklist in `CHANGELOG.md`). **This file is tracked in git.**

Add new entries below the appropriate heading.

## Added

## Fixed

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

## Changed
