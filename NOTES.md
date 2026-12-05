# NOTES

## Branch: feat/linux-lowend-compat (low-end CPU compat)

### Device (why this fork build)
- Pentium 997 = x86-64-v2 (no AVX2). Upstream v1.2.1 .deb fails: libpdfium not
  found (broken RUNPATH in syncfusion plugin) + spurious x86-64-v3 ELF note.
- Keyring abort (PR #27) already fixed in HEAD; seen only when run as root.

### Files touched
- `.github/workflows/linux-compat.yml` (new): dispatch/push Linux-only .deb.
  Guards no AVX2 (objdump), strips .note.gnu.property, strips symbols,
  packages .deb, wrapper exports LD_LIBRARY_PATH=/usr/lib/desky/lib.
- `NOTES.md` (new, this file).

### Install/test loop
- `gh run download <run-id> -n desky-linux-compat` (artifact ~69MB)
- `sudo apt install ./desky-linux-compat-x64.deb` (pkg: desky 1.2.1+20)
- Launch as uid 1000: `/usr/bin/desky` — wrapper handles libpdfium.
- Verified: window "Desky - Focus & Study Timer", prefs save, API live, 30s+.

### Env gotcha (opencode shell)
- Tool shell = root in user namespace; gh keyring unreadable. Run gh/git push
  as: `sudo -u shuvo env HOME=/home/shuvo PATH=/home/shuvo/.local/bin:/usr/bin:/bin gh ...`
- Old root-run left root-owned `~/.local/share/com.desky.desky` — chown'd back.
- Root-owned `/usr/lib/desky/desky.orig-v3note` backup of upstream binary.

### Done
- CI build, install, verified stable launch (2 restarts, no abort).
- Google OAuth enabled: secrets GOOGLE_CLIENT_ID/SECRET in repo, dart-defines in CI (96ff92e). Browser flow opens default browser, localhost callback.

### Phone sync fix (timer)
- Root causes found in live log: `TimerNotifier` loaded subjects once at
  construction (before JWT) and `reconcileWithServer` read `dl.is`, which the
  live `/logs/day` never sends -> reconcile was dead; huge chat polling noise
  is unrelated (group screen).
- Fix: main.dart refreshes subjects+reconcile on auth flip and on resume;
  timer_notifier `_serverIsStudying` (dl.is else st>sp instants), 20s poll for
  whole session (20s/60s idle totals reload), pause/stop keep poll alive.
- Tests: 2 new cases in timer_session_resync_test (adopt/stop via instants).
- Note: app timezone was America/Sao_Paulo but account is Asia/Dhaka (cotz);
  set Country -> Bangladesh in settings for correct study-day boundary.

### Next
- Verified live (2026-12-06): after login 10 phone subjects load; phone-start
  adopted in <=20s (log `adopted active ypt session`, snapshot written);
  phone-stop released in <=20s (`reports no active session`); idle totals
  refresh from dl.sm (~60s). Known limit: open session's subject is not in
  /logs/day (dl.ls = completed only), so an adopted session shows the last
  completed subject until it stops.
- Merge to main when confirmed; consider upstreaming RUNPATH + note fixes.
