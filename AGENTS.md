#AGENTS.MD

# Rules (Desky Flutter Fork)

- NEVER compile locally (weak CPU). No `flutter build`, `flutter run`, or `flutter test`. Builds run only in GitHub Actions.
- Read `NOTES.md` first (if it exists). Don't re-read files it already maps.
- Never read whole directories. Use `rg`/`grep` for symbols, then read only the needed line ranges.
- Minimal, literal edits. No refactors, renames, reformatting, or unrelated files.
- Match existing code style (Dart 3.x, Riverpod, standard Flutter patterns).
- No new dependencies. Keep the binary small and fast.
- After each task, update `NOTES.md` (max 100 lines): files touched, key functions with file paths, done, next.
- Reply format: changed files, one line each. No long explanations.
- Commit small with clear messages.

## Upstream Compatibility
- This is a fork of `huneyoliv/desky`. Keep changes isolated (e.g., `lib/features/custom/`). Do not rewrite original features unless necessary to avoid merge conflicts.

## CI/CD & Build Rules
- All CI builds must target a native `.deb` package for Linux.
- Ensure the CI workflow strips debug symbols (`strip --strip-unneeded`) to minimize the artifact size.
- **ENABLE GITHUB ACTIONS CACHING:** You MUST implement caching in the `.github/workflows/` files. Cache the Flutter SDK, the `.pub-cache`, and any CMake/Ninja build artifacts. This drastically reduces build times and saves GitHub Actions minutes.
- **Stop immediately after `git push`:** Do NOT run `sleep`, `gh run watch`, or `gh run list` to poll GitHub Actions builds.
- Report the pushed branch/commit and wait for the user to share CI results or logs if a build fails.

