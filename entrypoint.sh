#!/bin/sh

set -e

log() {
  level="$1"; shift
  printf '[%s] [%-5s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$*"
}

if [ ! -z "$TZ" ]
then
  cp /usr/share/zoneinfo/$TZ /etc/localtime
  echo $TZ > /etc/timezone
fi

rm -f /tmp/copy.pid

if [ -z "$COPY_SRC" ] || [ -z "$COPY_DEST" ]
then
  log INFO "No COPY_SRC and COPY_DEST found. Starting rclone config"
  rclone config $RCLONE_OPTS
  log INFO "Define COPY_SRC and COPY_DEST to start copy process."
else
  # COPY_SRC and COPY_DEST setup
  # run copy either once or in cron depending on CRON
  if [ -z "$CRON" ]
  then
    log INFO "No CRON setting found. Running copy once."
    log INFO "Add CRON=\"0 0 * * *\" to perform copy every midnight"
    /copy.sh
  else
    if [ -z "$FORCE_COPY" ]
    then
      log INFO "Add FORCE_COPY=1 to perform a copy upon boot"
    else
      /copy.sh
    fi

    # Setup cron schedule
    crontab -d
    echo "$CRON /copy.sh >>/tmp/copy.log 2>&1" > /tmp/crontab.tmp
    crontab /tmp/crontab.tmp
    rm /tmp/crontab.tmp

    # Start cron
    log INFO "Starting crond ..."
    touch /tmp/copy.log
    touch /tmp/crond.log
    crond -b -l 0 -L /tmp/crond.log
    log INFO "crond started"
    tail -F /tmp/crond.log /tmp/copy.log
  fi
fi

