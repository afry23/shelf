#!/bin/sh
# Stands in for rclone in the tests. It writes its arguments, one per line, to $FAKE_RCLONE_DIR/args and does
# what the files of that folder say: "slow" makes it wait, "fail" holds the message of a failed run.
printf '%s\n' "$@" > "$FAKE_RCLONE_DIR/args"
if [ -f "$FAKE_RCLONE_DIR/slow" ]; then sleep 2; fi
if [ -f "$FAKE_RCLONE_DIR/fail" ]; then
  echo "2026/12/12 10:00:00 NOTICE: a line before the reason" >&2
  cat "$FAKE_RCLONE_DIR/fail" >&2
  exit 1
fi
