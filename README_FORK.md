# Desky — Custom Fork (shuvo582)

Forked from [huneyoliv/desky](https://github.com/huneyoliv/desky). 
A modern Flutter desktop client for the Yeolpumta (YPT) study platform, optimized for low-end PCs via remote builds.

> **Note:** The original `README.md` is preserved for upstream compatibility. This file tracks fork-specific changes and workflows.

## 🎯 Fork Constraints
- **No Local Builds:** Compilation is strictly handled by GitHub Actions (low-end PC limitation).
- **Minimal Upstream Friction:** Code stays as close to upstream as possible for easy syncing.
- **Target OS:** Linux (Native `.deb` with stripped symbols for smaller size).

## 🚀 How to Build & Install
Because local builds are disabled, this fork relies entirely on CI/CD.

1. **Sync with Upstream:**
   ```bash
   git fetch upstream
   git merge upstream/main
   ```
2. **Push to trigger CI:**
   ```bash
   git push origin feat/linux-lowend-compat
   ```
   The `linux-compat.yml` workflow builds a `.deb` for low-end CPUs (x86-64-v2
   compatible). Download the artifact from the run summary.

3. **Install the .deb:**
   ```bash
   gh run download <run-id> -n desky-linux-compat
   sudo apt install ./desky-linux-compat-x64.deb
   /usr/bin/desky
   ```
   The wrapper script exports `LD_LIBRARY_PATH=/usr/lib/desky/lib` so
   `libpdfium.so` resolves correctly despite upstream's broken RUNPATH.

## 🔧 Fork-Specific Changes

- **Linux compat CI** (`.github/workflows/linux-compat.yml`): strips
  x86-64-v3 `.note.gnu.property`, strips debug symbols, packages `.deb` with
  a launcher wrapper.
- **Phone session sync** (`lib/features/timer/timer_notifier.dart`): polls
  YPT server every 20s to detect phone-started sessions and reflect them on
  desktop. Subjects refresh on auth flip and app resume.
- **Google OAuth** (`lib/main.dart`): OAuth secrets passed as `--dart-define`
  in CI; browser login flow with localhost callback.
