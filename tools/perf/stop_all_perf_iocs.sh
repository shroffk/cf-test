#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=perf_common.sh
source "$SCRIPT_DIR/perf_common.sh"

usage() {
  cat <<'EOF'
Usage: stop_all_perf_iocs.sh [options]

Options:
  -c, --count N   Stop the first N configured IOCs (default: all)
      --dry-run   Print actions without stopping processes or changing state
  -h, --help      Show this help
EOF
}

count=0
dry_run=false

while (($# > 0)); do
  case "$1" in
    -c|--count)
      (($# >= 2)) || perf_die "$1 requires a value."
      count=$2
      shift 2
      ;;
    --dry-run)
      dry_run=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      perf_die "Unknown option: $1"
      ;;
  esac
done

perf_load_manifest
[[ "$count" =~ ^[0-9]+$ ]] || perf_die "Count must be an integer."
count=$((10#$count))
if ((count == 0)); then
  count=$PERF_NUM_IOCS
fi
perf_validate_count "$count"

state_file="$SCRIPT_DIR/perf_ioc_processes.linux.json"
if [[ ! -f "$state_file" ]]; then
  printf 'Warning: no perf IOC state file found at %s\n' "$state_file" >&2
  exit 0
fi

if ! state_lines=$(
  "$PERF_PYTHON" - "$state_file" <<'PY'
import base64
import json
import sys

with open(sys.argv[1], encoding="ascii") as stream:
    loaded = json.load(stream)
entries = loaded if isinstance(loaded, list) else [loaded]
separator = "\x1f"
for entry in entries:
    if not isinstance(entry, dict):
        continue
    encoded = base64.b64encode(json.dumps(entry).encode("utf-8")).decode("ascii")
    values = (
        entry.get("IocName", ""),
        str(entry.get("ProcessId", "")),
        entry.get("ProcessStartId", ""),
        encoded,
    )
    if any(separator in value for value in values):
        raise SystemExit("Invalid control character in process state")
    print(separator.join(values))
PY
); then
  perf_die "Unable to read process state from $state_file."
fi

declare -A target_names=()
for ((index = 1; index <= count; index++)); do
  printf -v suffix '%02d' "$index"
  target_names["${PERF_IOC_PREFIX}${suffix}"]=1
done

remaining_file=$(mktemp)
trap 'rm -f -- "$remaining_file"' EXIT
stopped=0
skipped=0
separator=$'\x1f'

while IFS="$separator" read -r ioc_name pid start_id encoded_entry; do
  [[ -n "$ioc_name" ]] || continue
  keep_entry=false

  if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
    if [[ -z "$start_id" ]]; then
      printf 'Warning: skipping %s: state has no Linux process start ID\n' "$ioc_name" >&2
      ((skipped += 1))
      continue
    fi
    if ! current_start_id=$(perf_process_start_id "$pid") || [[ "$current_start_id" != "$start_id" ]]; then
      printf 'Warning: skipping %s: PID %s was reused by another process\n' "$ioc_name" "$pid" >&2
      ((skipped += 1))
      continue
    fi

    if [[ -n ${target_names[$ioc_name]+set} ]]; then
      printf 'Stopping %s (PID %s)\n' "$ioc_name" "$pid"
      if ! $dry_run; then
        kill "$pid"
      fi
      ((stopped += 1))
    else
      keep_entry=true
    fi
  elif [[ -z ${target_names[$ioc_name]+set} ]]; then
    keep_entry=true
  else
    printf 'Skipping %s: process is not running\n' "$ioc_name"
    ((skipped += 1))
  fi

  if $keep_entry; then
    printf '%s\n' "$encoded_entry" >>"$remaining_file"
  fi
done <<<"$state_lines"

if ! $dry_run; then
  if [[ -s "$remaining_file" ]]; then
    "$PERF_PYTHON" - "$remaining_file" "$state_file" <<'PY'
import base64
import json
import os
import sys

source, destination = sys.argv[1:]
entries = []
with open(source, encoding="ascii") as stream:
    for line in stream:
        encoded = line.strip()
        if encoded:
            entries.append(json.loads(base64.b64decode(encoded)))

temporary = f"{destination}.tmp"
with open(temporary, "w", encoding="ascii") as stream:
    json.dump(entries, stream, indent=2)
    stream.write("\n")
os.replace(temporary, destination)
PY
  else
    rm -f -- "$state_file"
  fi
fi

printf 'Stopped %d perf IOC process(es); skipped %d.\n' "$stopped" "$skipped"
