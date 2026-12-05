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

### Next
- Google OAuth enabled: secrets GOOGLE_CLIENT_ID/SECRET in repo, dart-defines in CI (96ff92e). Browser flow opens default browser, localhost callback. TODO: test timer/pdf; Impeller perf.
- Merge to main when confirmed; consider upstreaming RUNPATH + note fixes.
