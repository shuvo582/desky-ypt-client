import 'dart:io';

/// Graceful "Shutdown PC" from inside the app.
///
/// The caller is responsible for stopping/syncing the study session BEFORE
/// invoking this: the network is still alive at that point, so the stop
/// reaches the YPT server and friends see the session closed. The power off
/// itself goes through `pkexec` (polkit password dialog on stock Ubuntu);
/// cancelling the dialog is harmless because the session is already synced.
Future<void> shutdownPc() async {
  try {
    await Process.run('pkexec', ['shutdown', '-h', 'now']);
  } catch (_) {}
}
