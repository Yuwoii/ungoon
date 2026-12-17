#!/usr/bin/env bash
# Gate 0 in one command: build the spike, boot a clean emulator, run the core case (< 10 min incl. boot).
#   apps/android/spikes/run-spike.sh 36                     # variant D, 500 ms, 20 cold + 20 warm launches
#   apps/android/spikes/run-spike.sh 37 scenarios           # any other spike.py command, see its header
#   apps/android/spikes/run-spike.sh 36 -- "core --n 5" "scenarios pip"   # several in one boot
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$here/../../.."
api="${1:?API level}"; shift
[ -n "${SKIP_BUILD:-}" ] || "$root/scripts/android/gradle.sh" -q :spikes:blocking:assembleDebug :spikes:victim:assembleDebug
export SPIKE_OUT="${SPIKE_OUT:-/mnt/data/ungoon/android/spike}"; mkdir -p "$SPIKE_OUT"
if [ "${1:-}" = -- ]; then shift; cmd=""; for c in "$@"; do cmd+="echo '### $c'; python3 '$here/spike.py' $c || echo FAILED; "; done
else cmd="python3 '$here/spike.py' ${*:-core}"; fi
exec "$root/scripts/android/emulator.sh" "$api" -- bash -c "$cmd"
