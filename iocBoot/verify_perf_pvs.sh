#!/bin/bash
# Quick PV verification using caget for perf IOCs
# Usage: ./verify_perf_pvs.sh [--count N] [--epics-base PATH] [--timeout SECS] [--caget-path PATH]

set -e

COUNT=1
EPICS_BASE="${EPICS_BASE:-/opt/epics/base}"
TIMEOUT_SECONDS=2
CAGET_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --count)
      COUNT="$2"
      shift 2
      ;;
    --epics-base)
      EPICS_BASE="$2"
      shift 2
      ;;
    --timeout)
      TIMEOUT_SECONDS="$2"
      shift 2
      ;;
    --caget-path)
      CAGET_PATH="$2"
      shift 2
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

if [[ $TIMEOUT_SECONDS -lt 1 ]] || [[ $TIMEOUT_SECONDS -gt 300 ]]; then
  echo "Error: --timeout must be between 1 and 300 seconds"
  exit 1
fi

# Find caget if not specified
if [[ -z "$CAGET_PATH" ]]; then
  CANDIDATE="$EPICS_BASE/bin/linux-x86_64/caget"
  if [[ -x "$CANDIDATE" ]]; then
    CAGET_PATH="$CANDIDATE"
  else
    # Try to find caget in PATH
    CAGET_PATH=$(command -v caget 2>/dev/null || true)
  fi
fi

if [[ -z "$CAGET_PATH" ]] || [[ ! -x "$CAGET_PATH" ]]; then
  echo "Error: Unable to find caget. Use --caget-path or --epics-base."
  exit 1
fi

# Define sample PVs
declare -a SAMPLE_PVS=(
  'TST{IOC:ioccf-perf-01}RecSyncState-Sts'
  'TST{IOC:ioccf-perf-01}RecSyncMsg-I'
  'TST{IOC:ioccf-perf-01}L001:AI:0001'
  'TST{IOC:ioccf-perf-01}L001:BI:0002'
  'TST{IOC:ioccf-perf-01}L001:STR:0003'
)

# Add last IOC PVs if Count > 1
if [[ $COUNT -gt 1 ]]; then
  LAST_IOC=$(printf 'ioccf-perf-%02d' "$COUNT")
  SAMPLE_PVS+=(
    "TST{IOC:$LAST_IOC}RecSyncState-Sts"
    "TST{IOC:$LAST_IOC}L100:AI:0997"
  )
fi

# Test each PV
FAILED=0
for pv in "${SAMPLE_PVS[@]}"; do
  OUTPUT=$("$CAGET_PATH" -w "$TIMEOUT_SECONDS" -t "$pv" 2>&1 || true)
  EXIT_CODE=$?

  if [[ $EXIT_CODE -eq 0 ]]; then
    echo "[OK]   $pv => $OUTPUT"
  else
    echo "[FAIL] $pv => $OUTPUT"
    ((FAILED++))
  fi
done

if [[ $FAILED -gt 0 ]]; then
  echo "Error: Verification failed for $FAILED PV(s)."
  exit 1
fi

echo "Verified ${#SAMPLE_PVS[@]} PV(s) successfully."
exit 0

