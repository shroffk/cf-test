#!/bin/bash
# Start multiple perf IOCs with optional staggered startup
# Usage: ./start_all_perf_iocs.sh [--count N] [--top PATH] [--delay-ms MS] [--dry-run]

set -e

COUNT=20
TOP="C:/git/epics/IOCs/cf-test"
DELAY_MS=500
DRY_RUN=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --count)
      COUNT="$2"
      shift 2
      ;;
    --top)
      TOP="$2"
      shift 2
      ;;
    --delay-ms)
      DELAY_MS="$2"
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

if [[ $DELAY_MS -lt 0 ]] || [[ $DELAY_MS -gt 600000 ]]; then
  echo "Error: --delay-ms must be between 0 and 600000"
  exit 1
fi

STATE_FILE="$(dirname "$0")/perf_ioc_processes.json"
STATE_ENTRIES=()

# Load existing state entries if file exists
if [[ -f "$STATE_FILE" ]]; then
  while IFS= read -r line; do
    [[ -n "$line" ]] && STATE_ENTRIES+=("$line")
  done < <(grep -oP '"IocName":\s*"\K[^"]+' "$STATE_FILE" 2>/dev/null || true)
fi

# Function to sleep in milliseconds
sleep_ms() {
  local ms=$1
  if command -v sleep &>/dev/null; then
    sleep "$(awk "BEGIN {printf \"%.3f\", $ms/1000}")"
  fi
}

# Function to get current UTC time in ISO 8601 format
get_utc_time() {
  date -u '+%Y-%m-%dT%H:%M:%S.%3NZ' 2>/dev/null || date -u '+%Y-%m-%dT%H:%M:%SZ'
}

# Start IOCs
STATE_JSON="["
for ((i = 1; i <= COUNT; i++)); do
  IOC_NAME=$(printf 'ioccf-perf-%02d' "$i")
  EXE_PATH="$TOP/bin/windows-x64-static/cf-test.exe"
  IOC_DIR="$TOP/iocBoot/$IOC_NAME"
  ST_CMD="st.cmd"

  echo "Starting $IOC_NAME"

  if [[ "$DRY_RUN" == true ]]; then
    echo "  DRY RUN: $EXE_PATH $IOC_DIR/$ST_CMD"
  else
    # Launch the IOC in the background
    (
      cd "$IOC_DIR"
      "$EXE_PATH" "$ST_CMD" &
      echo $!
    ) &

    # Get the PID (simplified; in real usage may need refinement)
    PROC_PID=$!
    START_TIME=$(get_utc_time)

    # Add to state array
    if [[ -n "$STATE_JSON" && "$STATE_JSON" != "[" ]]; then
      STATE_JSON="$STATE_JSON,"
    fi
    STATE_JSON="$STATE_JSON{\"IocName\":\"$IOC_NAME\",\"ProcessId\":$PROC_PID,\"WorkingDirectory\":\"$IOC_DIR\",\"StartedAtUtc\":\"$START_TIME\",\"StCmd\":\"$ST_CMD\"}"

    # Stagger if not the last IOC
    if [[ $i -lt $COUNT ]] && [[ $DELAY_MS -gt 0 ]]; then
      sleep_ms "$DELAY_MS"
    fi
  fi
done

STATE_JSON="$STATE_JSON]"

# Write state file if not dry-run
if [[ "$DRY_RUN" != true ]]; then
  echo "$STATE_JSON" > "$STATE_FILE"
fi

echo "Launched $COUNT perf IOC process(es)."

