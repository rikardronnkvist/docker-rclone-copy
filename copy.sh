#!/bin/sh

set -e
set -o pipefail

RUN_LOG=/tmp/copy.run.log
RUN_STATUS=failure
RUN_START=$(date +%s)

log() {
  level="$1"; shift
  printf '[%s] [%-5s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$*"
}

# Read totals from the last stats block that rclone printed. Prints nothing if
# there is none, for example when COPY_OPTS hides the stats.
rclone_stats() {
  awk '
    function bytes(n, unit) {
      return n * 1024 ^ (index("BKMGTPE", substr(unit, 1, 1)) - 1)
    }
    /^Transferred:/ && $3 ~ /^([KMGTPE]i)?B$/ { size = bytes($2, $3); files = 0; checks = 0; found = 1; next }
    /^Transferred:/ { files = $2 }
    /^Checks:/      { checks = $2 }
    END { if (found) printf " files=%d checks=%d size_bytes=%.0f", files, checks, size }
  ' "$RUN_LOG"
}

# Write one logfmt line that sums up the run, for searching and graphing
on_exit() {
  errors=0
  stats=""
  if [ "$RUN_STATUS" != "skipped" ] && [ -f "$RUN_LOG" ]
  then
    errors=$(grep -cE '^[0-9/]+ [0-9:]+ (ERROR|CRITICAL) *:' "$RUN_LOG" || true)
    stats=$(rclone_stats)
  fi

  level=INFO
  if [ "$RUN_STATUS" = "failure" ]
  then
    level=ERROR
    # Not every failure is logged by rclone with an error level
    [ "$errors" -gt 0 ] || errors=1
  fi
  log "$level" "SUMMARY status=$RUN_STATUS duration_s=$(($(date +%s) - RUN_START)) errors=$errors$stats"
}
trap on_exit EXIT

log INFO "Starting copy.sh pid $$"

if [ `lsof | grep $0 | wc -l | tr -d ' '` -gt 1 ]
then
  RUN_STATUS=skipped
  log WARN "A previous copy is still running. Skipping new copy command."
else

  echo $$ > /tmp/copy.pid
  rm -f "$RUN_LOG"

  list_rc=0
  listing="$(rclone ls $COPY_SRC $RCLONE_OPTS)" || list_rc=$?

  if [ -n "$listing" ]; then
    if [ -z "$CHECK_URL" ]
    then
      log INFO "Define CHECK_URL with https://healthchecks.io to monitor sync job"
    else
      log INFO "Sending start ping to $CHECK_URL/start"
      curl -fsS -m 10 --retry 5 "$CHECK_URL/start" > /dev/null
    fi

    # the source directory is not empty
    # it can be synced without clear data loss
    log INFO "Starting rclone copy $COPY_SRC $COPY_DEST $RCLONE_OPTS $COPY_OPTS"
    rclone copy $COPY_SRC $COPY_DEST $RCLONE_OPTS $COPY_OPTS 2>&1 | tee "$RUN_LOG"
    RUN_STATUS=success

    if [ -n "$CHECK_URL" ]
    then
      log INFO "Sending ping to $CHECK_URL"
      curl -fsS -m 10 --retry 5 "$CHECK_URL" > /dev/null
    fi

  elif [ "$list_rc" -ne 0 ]; then
    log ERROR "Could not list source $COPY_SRC (rclone exit code $list_rc). Skipping copy command."
  else
    RUN_STATUS=skipped
    log WARN "Source directory is empty. Skipping copy command."
  fi

  rm -f /tmp/copy.pid

fi
