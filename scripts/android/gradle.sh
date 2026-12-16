#!/usr/bin/env bash
# The only way to run Gradle for apps/android: one build at a time across all agents, shared with the emulator
# (scripts/android/emulator.sh takes the same lock), heap and workers capped in apps/android/gradle.properties.
#   scripts/android/gradle.sh :core:test            # waits for the lock, then builds
#   UNGOON_LOCK_WAIT=60 scripts/android/gradle.sh … # give up (exit 75) after 60 s of waiting
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$here/env.sh"
cd "$here/../../apps/android"
[ "$#" -gt 0 ] || set -- assembleDebug
wait="${UNGOON_LOCK_WAIT:-3600}"
export -f ungoon_polite
# -o: the lock dies with flock itself and is not inherited by Gradle's children.
exec flock -o -E 75 -w "$wait" "$UNGOON_HEAVY_LOCK" \
  bash -c 'ungoon_polite ./gradlew --no-daemon --console=plain "$@"' gradle "$@"
