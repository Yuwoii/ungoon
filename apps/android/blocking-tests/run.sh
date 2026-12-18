#!/usr/bin/env bash
# The emulator suite of :blocking in one command. Each suite gets a fresh emulator (about 4-13 min).
#   apps/android/blocking-tests/run.sh 36                        # all suites
#   apps/android/blocking-tests/run.sh 37 holes loops            # some
#   ONLY="pip clock" apps/android/blocking-tests/run.sh 35 holes # some checks (by the start of their names)
# Raw logs and pictures: $ENGINE_OUT. Exit code 1 when a check failed.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$here/../../.."
. "$root/scripts/android/env.sh"
api="${1:?API level}"; shift
export PYTHONDONTWRITEBYTECODE=1
export ENGINE_OUT="${ENGINE_OUT:-${ANDROID_ROOT_DIR:-/tmp}/engine}"; mkdir -p "$ENGINE_OUT"
[ -n "${SKIP_BUILD:-}" ] || "$root/scripts/android/gradle.sh" -q :blocking-tests:assembleDebug :spikes:victim:assembleDebug :spikes:helper:assembleDebug || exit 1
failed=0
for suite in "${@:-holes above lockouts holds recovery loops cost}"; do for one in $suite; do
  "$root/scripts/android/emulator.sh" "$api" -- python3 -u "$here/suite/$one.py" ${ONLY:-} 2>&1 | tee "$ENGINE_OUT/$one-api$api${ONLY:+-part}.log"
  [ "${PIPESTATUS[0]}" = 0 ] || failed=1
done; done
exit $failed
