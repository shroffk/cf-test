#!/bin/bash
# Stop tracked perf IOCs safely using state file
# Usage: ./stop_all_perf_iocs.sh [--count N] [--dry-run]

set -e

COUNT=20
DRY_RUN=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --count)
      COUNT="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
done

if [[ $COUNT -lt 1 ]] || [[ $COUNT -gt 20 ]]; then
  echo "Error: --count must be between 1 and 20"
  exit 1
fi

STATE_FILE="$(dirname "$0")/perf_ioc_processes.json"

if [[ ! -f "$STATE_FILE" ]]; then
  echo "Warning: No perf IOC state file found at $STATE_FILE"
  exit 0
fi

# Parse JSON and track processes to stop
STOPPED=0
SKIPPED=0
REMAINING="["

# Build target names
declare -a TARGET_NAMES
for ((i = 1; i <= COUNT; i++)); do
  TARGET_NAMES+=($(printf 'ioccf-perf-%02d' "$i"))
done

# Process each entry in state file
while IFS= read -r line; do
  if [[ "$line" =~ \"IocName\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
    IOC_NAME="${BASH_REMATCH[1]}"

    # Extract ProcessId
    if [[ "$line" =~ \"ProcessId\"[[:space:]]*:[[:space:]]*([0-9]+) ]]; then
      PID="${BASH_REMATCH[1]}"

      # Check if this is a target IOC
      if [[ " ${TARGET_NAMES[@]} " =~ " $IOC_NAME " ]]; then
        # Check if process is running
        if kill -0 "$PID" 2>/dev/null; then
          echo "Stopping $IOC_NAME (PID $PID)"
          if [[ "$DRY_RUN" != true ]]; then
            kill -9 "$PID" 2>/dev/null || true
          fi
          ((STOPPED++))
        else
          echo "Skipping $IOC_NAME: process is not running"
          ((SKIPPED++))
        fi
      else
        # Keep non-target entries
        if [[ -n "$REMAINING" && "$REMAINING" != "[" ]]; then
          REMAINING="$REMAINING,"
        fi
        REMAINING="$REMAINING$line"
      fi
    fi
  fi
done < "$STATE_FILE"

REMAINING="$REMAINING]"

# Update state file if not dry-run
if [[ "$DRY_RUN" != true ]]; then
  if [[ "$REMAINING" == "[]" ]]; then
    rm -f "$STATE_FILE"
  else
    echo "$REMAINING" > "$STATE_FILE"
  fi
fi

echo "Stopped $STOPPED perf IOC process(es); skipped $SKIPPED."

