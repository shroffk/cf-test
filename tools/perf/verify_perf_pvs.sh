#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=perf_common.sh
source "$SCRIPT_DIR/perf_common.sh"

usage() {
  cat <<'EOF'
Usage: verify_perf_pvs.sh [options]

Options:
  -c, --count N          Verify the first and Nth IOC (default: 1)
  -e, --epics-base PATH  EPICS Base path (default: manifest value)
  -w, --timeout SEC      caget timeout in seconds (default: 2)
      --caget PATH        Explicit caget executable
  -h, --help              Show this help
EOF
}

count=1
epics_base=""
timeout_seconds=2
caget_path=""

while (($# > 0)); do
  case "$1" in
    -c|--count)
      (($# >= 2)) || perf_die "$1 requires a value."
      count=$2
      shift 2
      ;;
    -e|--epics-base)
      (($# >= 2)) || perf_die "$1 requires a value."
      epics_base=$2
      shift 2
      ;;
    -w|--timeout)
      (($# >= 2)) || perf_die "$1 requires a value."
      timeout_seconds=$2
      shift 2
      ;;
    --caget)
      (($# >= 2)) || perf_die "$1 requires a value."
      caget_path=$2
      shift 2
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
perf_validate_count "$count"
[[ "$timeout_seconds" =~ ^[1-9][0-9]*$ ]] || perf_die "Timeout must be a positive integer."
timeout_seconds=$((10#$timeout_seconds))

if [[ -z "$epics_base" ]]; then
  epics_base=$PERF_EPICS_BASE
fi
if [[ -z "$caget_path" ]]; then
  candidate="$epics_base/bin/$PERF_ARCH/caget"
  if [[ -x "$candidate" ]]; then
    caget_path=$candidate
  elif command -v caget >/dev/null 2>&1; then
    caget_path=$(command -v caget)
  fi
fi
[[ -n "$caget_path" && -x "$caget_path" ]] ||
  perf_die "Unable to find caget. Use --caget or --epics-base."

record_suffix() {
  local index=$1 number
  printf -v number '%04d' "$index"
  case $((index % 3)) in
    1) printf 'AI:%s\n' "$number" ;;
    2) printf 'BI:%s\n' "$number" ;;
    0) printf 'STR:%s\n' "$number" ;;
  esac
}

sample_pvs=(
  "TST{IOC:${PERF_IOC_PREFIX}01}RecSyncState-Sts"
  "TST{IOC:${PERF_IOC_PREFIX}01}RecSyncMsg-I"
)

initial_sample_count=$PERF_PVS_PER_LOAD
if ((initial_sample_count > 3)); then
  initial_sample_count=3
fi
for ((index = 1; index <= initial_sample_count; index++)); do
  sample_pvs+=("TST{IOC:${PERF_IOC_PREFIX}01}L001:$(record_suffix "$index")")
done

if ((count > 1)); then
  printf -v last_ioc '%s%02d' "$PERF_IOC_PREFIX" "$count"
  printf -v last_load '%03d' "$PERF_LOADS_PER_IOC"
  sample_pvs+=(
    "TST{IOC:${last_ioc}}RecSyncState-Sts"
    "TST{IOC:${last_ioc}}L${last_load}:$(record_suffix "$PERF_PVS_PER_LOAD")"
  )
fi

failed=0
for pv in "${sample_pvs[@]}"; do
  if output=$("$caget_path" -w "$timeout_seconds" -t "$pv" 2>&1); then
    printf '[OK]   %s => %s\n' "$pv" "$output"
  else
    printf '[FAIL] %s => %s\n' "$pv" "$output"
    ((failed += 1))
  fi
done

if ((failed > 0)); then
  perf_die "Verification failed for $failed PV(s)."
fi

printf 'Verified %d PV(s) successfully.\n' "${#sample_pvs[@]}"
