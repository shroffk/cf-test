#!/usr/bin/env bash

PERF_SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
PERF_MANIFEST_FILE="$PERF_SCRIPT_DIR/perf-test.json"
PERF_PYTHON=${PYTHON:-python3}

perf_die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

perf_load_manifest() {
  [[ -f "$PERF_MANIFEST_FILE" ]] ||
    perf_die "No performance-test manifest found at $PERF_MANIFEST_FILE. Run generate_perf_iocs.py first."
  command -v "$PERF_PYTHON" >/dev/null 2>&1 ||
    perf_die "Python 3 is required to read $PERF_MANIFEST_FILE."

  local values
  if ! values=$(
    "$PERF_PYTHON" - "$PERF_MANIFEST_FILE" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="ascii") as stream:
    config = json.load(stream)

if config.get("schema_version") != 1:
    raise SystemExit(
        f"Unsupported performance-test manifest schema: {config.get('schema_version')}"
    )

integer_keys = ("num_iocs", "loads_per_ioc", "pvs_per_load")
for key in integer_keys:
    if not isinstance(config.get(key), int) or config[key] < 1:
        raise SystemExit(f"Invalid {key} in performance-test manifest")

string_keys = ("arch", "binary_name", "ioc_name_prefix", "epics_base_path")
for key in string_keys:
    if not isinstance(config.get(key), str) or not config[key]:
        raise SystemExit(f"Invalid {key} in performance-test manifest")

for key in (*integer_keys, *string_keys):
    print(config[key])
PY
  ); then
    perf_die "Unable to read performance-test manifest."
  fi

  mapfile -t PERF_CONFIG_VALUES <<<"$values"
  [[ ${#PERF_CONFIG_VALUES[@]} -eq 7 ]] || perf_die "Incomplete performance-test manifest."

  PERF_NUM_IOCS=${PERF_CONFIG_VALUES[0]}
  PERF_LOADS_PER_IOC=${PERF_CONFIG_VALUES[1]}
  PERF_PVS_PER_LOAD=${PERF_CONFIG_VALUES[2]}
  PERF_ARCH=${PERF_CONFIG_VALUES[3]}
  PERF_BINARY_NAME=${PERF_CONFIG_VALUES[4]}
  PERF_IOC_PREFIX=${PERF_CONFIG_VALUES[5]}
  PERF_EPICS_BASE=${PERF_CONFIG_VALUES[6]}
}

perf_validate_count() {
  local count=$1
  [[ "$count" =~ ^[0-9]+$ ]] || perf_die "Count must be an integer."
  ((count >= 1 && count <= PERF_NUM_IOCS)) ||
    perf_die "Count must be between 1 and $PERF_NUM_IOCS."
}

perf_process_start_id() {
  local pid=$1
  [[ -r "/proc/$pid/stat" ]] || return 1

  local stat rest
  local -a fields
  stat=$(<"/proc/$pid/stat")
  rest=${stat##*) }
  read -r -a fields <<<"$rest"
  [[ ${#fields[@]} -ge 20 ]] || return 1
  printf '%s\n' "${fields[19]}"
}
