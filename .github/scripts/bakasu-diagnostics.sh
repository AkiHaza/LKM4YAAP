#!/usr/bin/env bash
set -euo pipefail

diag="${RUNNER_TEMP:?}/bakasu-diagnostics"

snapshot() {
  printf '\n[BakaSU memory] %s (UTC)\n' "$(date -u +%FT%T)"
  grep -E '^(MemAvailable|SwapTotal|SwapFree):' /proc/meminfo
  grep '^oom_kill ' /proc/vmstat || :
  local group file
  group="/sys/fs/cgroup$(awk -F: '$1 == "0" {print $3}' /proc/self/cgroup)"
  for file in memory.current memory.max memory.peak memory.events; do
    if [[ -r "$group/$file" ]]; then
      printf '%s: ' "$file"
      tr '\n' ' ' < "$group/$file"
      printf '\n'
    fi
  done
  # RSS is in KiB. Avoid printing unrelated processes' command-line arguments.
  ps -eo pid,ppid,stat,rss,%cpu,comm --sort=-rss | sed -n '1,11p'
}

record_build() {
  local status=0 sampler started
  started=$(date +%s)
  printf '[BakaSU build]'
  printf ' %q' "$@"
  printf '\n'
  snapshot
  (while sleep 15; do snapshot; done) &
  sampler=$!
  "$@" || status=$?
  kill "$sampler" 2>/dev/null || :
  wait "$sampler" 2>/dev/null || :
  snapshot
  if (( status != 0 )); then
    # On hosted Ubuntu, the kernel journal can identify the OOM victim by PID.
    sudo -n journalctl -k --no-pager --since "@$started" \
      --grep='oom-kill|[Oo]ut of memory|Killed process|oom_reaper' || :
  fi
  printf '[BakaSU build] exit=%d\n' "$status"
  printf '%d\n' "$status" > "$diag/status"
}

case "${1:?expected start or finish}" in
  start)
    shift
    mkdir -p "$diag"
    # Detach all runner pipes so the next step can upload a checkpoint mid-build.
    record_build "$@" </dev/null > "$diag/build.log" 2>&1 &
    pid=$!
    echo "$pid" > "$diag/pid"
    for ((i=0; i<60; i++)); do
      [[ ! -s "$diag/status" ]] && kill -0 "$pid" 2>/dev/null || break
      sleep 1
    done
    cp "$diag/build.log" "$diag/early.log"
    cat "$diag/early.log"
    ;;
  finish)
    # Continue the live log at exactly the end of the uploaded checkpoint.
    offset=$(stat -c %s "$diag/early.log")
    tail --pid="$(<"$diag/pid")" -c "+$((offset + 1))" -f "$diag/build.log"
    if [[ ! -s "$diag/status" ]]; then
      echo 'BakaSU build process disappeared before recording its exit status.' >&2
      exit 1
    fi
    exit "$(<"$diag/status")"
    ;;
  *) echo 'Expected start or finish' >&2; exit 2 ;;
esac
