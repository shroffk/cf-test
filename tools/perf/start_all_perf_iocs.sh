#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=perf_common.sh
source "$SCRIPT_DIR/perf_common.sh"

usage() {
  cat <<'EOF'
Usage: start_all_perf_iocs.sh [options]

Options:
  -c, --count N       Start the first N configured IOCs (default: all)
  -t, --top PATH      IOC application root (default: repository root)
  -d, --delay-ms N    Delay between starts in milliseconds (default: 500)
      --dry-run       Print commands without starting processes
  -h, --help          Show this help
EOF
}

count=0
top=""
delay_ms=500
dry_run=false

while (($# > 0)); do
  case "$1" in
    -c|--count)
      (($# >= 2)) || perf_die "$1 requires a value."
      count=$2
      shift 2
      ;;
    -t|--top)
      (($# >= 2)) || perf_die "$1 requires a value."
      top=$2
      shift 2
      ;;
    -d|--delay-ms)
      (($# >= 2)) || perf_die "$1 requires a value."
      delay_ms=$2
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
[[ "$delay_ms" =~ ^[0-9]+$ ]] || perf_die "Delay must be a non-negative integer."
delay_ms=$((10#$delay_ms))
((delay_ms <= 600000)) || perf_die "Delay must not exceed 600000 milliseconds."

if [[ -z "$top" ]]; then
  top=$(cd -- "$SCRIPT_DIR/../.." && pwd)
fi

state_file="$SCRIPT_DIR/perf_ioc_processes.linux.json"

update_state() {
  local ioc_name=$1 pid=$2 start_id=$3 working_directory=$4 st_cmd=$5
  "$PERF_PYTHON" - "$state_file" "$ioc_name" "$pid" "$start_id" \
    "$working_directory" "$st_cmd" <<'PY'
import datetime
import json
import os
import sys

path, ioc_name, pid, start_id, working_directory, st_cmd = sys.argv[1:]
entries = []
if os.path.exists(path):
    try:
        with open(path, encoding="ascii") as stream:
            loaded = json.load(stream)
        if isinstance(loaded, list):
            entries = [entry for entry in loaded if isinstance(entry, dict)]
        elif isinstance(loaded, dict):
            entries = [loaded]
    except (OSError, ValueError) as error:
        print(f"Warning: ignoring unreadable state file {path}: {error}", file=sys.stderr)

entries = [entry for entry in entries if entry.get("IocName") != ioc_name]
entries.append(
    {
        "IocName": ioc_name,
        "ProcessId": int(pid),
        "ProcessStartId": start_id,
        "WorkingDirectory": working_directory,
        "StartedAtUtc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "StCmd": st_cmd,
    }
)
entries.sort(key=lambda entry: entry.get("IocName", ""))
temporary = f"{path}.tmp"
with open(temporary, "w", encoding="ascii") as stream:
    json.dump(entries, stream, indent=2)
    stream.write("\n")
os.replace(temporary, path)
PY
}

for ((index = 1; index <= count; index++)); do
  printf -v suffix '%02d' "$index"
  ioc_name="${PERF_IOC_PREFIX}${suffix}"
  exe_path="$top/bin/$PERF_ARCH/$PERF_BINARY_NAME"
  ioc_dir="$top/iocBoot/$ioc_name"
  st_cmd=st.cmd

  printf 'Starting %s\n' "$ioc_name"
  if $dry_run; then
    printf '  DRY RUN: %q %q\n' "$exe_path" "$ioc_dir/$st_cmd"
    continue
  fi

  [[ -x "$exe_path" ]] || perf_die "IOC executable is not executable: $exe_path"
  [[ -d "$ioc_dir" ]] || perf_die "IOC directory does not exist: $ioc_dir"
  [[ -f "$ioc_dir/$st_cmd" ]] || perf_die "IOC startup file does not exist: $ioc_dir/$st_cmd"

  (
    cd -- "$ioc_dir"
    exec "$exe_path" "$st_cmd"
  ) >"$ioc_dir/perf-ioc.out.log" 2>&1 &
  pid=$!

  if ! start_id=$(perf_process_start_id "$pid"); then
    kill "$pid" 2>/dev/null || true
    perf_die "Unable to record process start ID for $ioc_name (PID $pid)."
  fi
  update_state "$ioc_name" "$pid" "$start_id" "$ioc_dir" "$st_cmd"

  if ((index < count && delay_ms > 0)); then
    printf -v delay_seconds '%d.%03d' "$((delay_ms / 1000))" "$((delay_ms % 1000))"
    sleep "$delay_seconds"
  fi
done

printf 'Launched %d perf IOC process(es).\n' "$count"
