#!/usr/bin/env bash
# End-to-end tests in one command: local Supabase stack (stack.sh) + debug app built against it + one fresh emulator
# running e2e.py, with simulated iPhone users (iphone.py). About 20 min.
#   apps/android/e2e/run.sh 36
#   SKIP_BUILD=1 …          use the APKs already built (CI builds them in the same job, after the stack is up)
#   KEEP_STACK=1 …          leave the stack running afterwards (it is stopped only if this run started it)
#   E2E_STRICT=1 …          known app bugs (BUG lines) fail the run too
# Output: $E2E_OUT (results.txt, pictures, logcat.txt, e2e-api<N>.log). Exit 1 when a check failed.
# The backend URL for the app is the stack's port as the emulator sees the computer (10.0.2.2); the publishable key
# comes from `supabase status` and goes to Gradle on the command line only, never into a file.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$here/../../.."
. "$root/scripts/android/env.sh"
api="${1:?API level}"
export PYTHONDONTWRITEBYTECODE=1
export E2E_OUT="${E2E_OUT:-${ANDROID_ROOT_DIR:-/tmp}/e2e}"; mkdir -p "$E2E_OUT"; rm -f "$E2E_OUT/results.txt" "$E2E_OUT"/*.png

command -v supabase >/dev/null || { echo "e2e: needs the Supabase CLI" >&2; exit 1; }
docker ps >/dev/null || { echo "e2e: needs Docker" >&2; exit 1; }
started=
if ! ( cd "${E2E_STACK:-$E2E_OUT/stack}" 2>/dev/null && supabase status >/dev/null 2>&1 ); then started=1; fi
envs="$("$here/stack.sh" up)" || { echo "e2e: stack did not start" >&2; exit 1; }
stop() { [ -n "$started" ] && [ -z "${KEEP_STACK:-}" ] && "$here/stack.sh" down >/dev/null 2>&1 || true; }
trap stop EXIT
while IFS='=' read -r k v; do export "$k=$v"; done <<<"$envs"
port="${E2E_API##*:}"

if [ -z "${SKIP_BUILD:-}" ]; then
  "$root/scripts/android/gradle.sh" -q :app:assembleDebug :spikes:victim:assembleDebug \
    "-Ploggout.backendUrl=http://10.0.2.2:$port" "-Ploggout.backendKey=$E2E_KEY" || exit 1
fi
UNGOON_EMU_MB="${UNGOON_EMU_MB:-2048}" "$root/scripts/android/emulator.sh" "$api" -- python3 -u "$here/e2e.py" 2>&1 | tee "$E2E_OUT/e2e-api$api.log"
exit "${PIPESTATUS[0]}"
