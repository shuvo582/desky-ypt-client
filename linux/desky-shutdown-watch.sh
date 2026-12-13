#!/bin/bash
# Desky shutdown watcher: closes Desky ~60 s before a scheduled shutdown so
# the study-session stop reaches the YPT server while the network is still up.
#
# systemd (and `shutdown -h +N`) writes the target time to
# /run/systemd/shutdown/scheduled as a microsecond timestamp on the first
# line. Poll it every 5 s; when the deadline is within 60 s, SIGTERM Desky
# (the app's signal handler exits cleanly and syncs). SIGKILL follows after a
# grace period in case the app is stuck. This process runs forever; systemd
# restarts it if it ever dies.

set -u
SCHED=/run/systemd/shutdown/scheduled
TARGET_PROC="/usr/lib/desky/desky"
GRACE_SECONDS=20

while true; do
    if [ -r "$SCHED" ]; then
        now_us=$(date +%s%6N) || now_us=""
        target_us=$(head -c 20 "$SCHED" | tr -dc '0-9')
        if [ -n "$now_us" ] && [ -n "$target_us" ]; then
            delta_us=$((target_us - now_us))
            # 60 s = 60000000 us
            if [ "$delta_us" -le 60000000 ]; then
                if pkill -TERM -f "$TARGET_PROC" 2>/dev/null; then
                    sleep "$GRACE_SECONDS"
                    pkill -KILL -f "$TARGET_PROC" 2>/dev/null || true
                    # Mission done for this shutdown event; systemd restarts
                    # us in case the shutdown was cancelled.
                    exit 0
                fi
            fi
        fi
    fi
    sleep 5
done
