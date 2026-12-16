#!/usr/bin/env bash
# Run a command against a fresh headless emulator, under the same lock as Gradle (never both at once).
#   scripts/android/emulator.sh 36 -- scripts/android/e2e.sh      # API level, then the command
#   KEEP_DATA=1 …   keep the AVD's data between runs (default: wiped)
# The command sees ANDROID_SERIAL. Build the APKs BEFORE calling this: Gradle would wait for the lock forever.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$here/env.sh"
api="${1:?API level}"; shift; [ "${1:-}" = -- ] && shift; [ "$#" -gt 0 ] || { echo "no command" >&2; exit 64; }
if [ -z "${UNGOON_EMU_LOCKED:-}" ]; then
  UNGOON_EMU_LOCKED=1 exec flock -o -E 75 -w "${UNGOON_LOCK_WAIT:-3600}" "$UNGOON_HEAVY_LOCK" "$0" "$api" -- "$@"
fi
case "$api" in 37) image="system-images;android-37.0;default;x86_64" ;; *) image="system-images;android-$api;default;x86_64" ;; esac
name="ungoon-$api"; port="${UNGOON_EMU_PORT:-5580}"; export ANDROID_SERIAL="emulator-$port"
mkdir -p "$ANDROID_AVD_HOME"
if [ ! -d "$ANDROID_AVD_HOME/$name.avd" ]; then
  echo no | avdmanager --silent create avd -n "$name" -k "$image" -d medium_phone >/dev/null
fi
wipe=(-wipe-data); [ -n "${KEEP_DATA:-}" ] && wipe=()
log="${TMPDIR:-/tmp}/ungoon-emulator-$api-$$.log"
ungoon_polite emulator -avd "$name" -port "$port" -no-window -no-audio -no-boot-anim -no-snapshot -no-metrics \
  -gpu swiftshader_indirect -memory "${UNGOON_EMU_MB:-2560}" -cores "${UNGOON_EMU_CORES:-4}" "${wipe[@]}" >"$log" 2>&1 &
pid=$!
cleanup() { adb -s "$ANDROID_SERIAL" emu kill >/dev/null 2>&1 || true
  for _ in $(seq 20); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done; kill -9 "$pid" 2>/dev/null || true; rm -f "$log"; }
trap cleanup EXIT INT TERM
booted=
for _ in $(seq "${UNGOON_BOOT_WAIT:-300}"); do
  kill -0 "$pid" 2>/dev/null || { echo "emulator died:" >&2; tail -20 "$log" >&2; exit 1; }
  [ "$(adb -s "$ANDROID_SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && { booted=1; break; }
  sleep 1
done
[ -n "$booted" ] || { echo "emulator did not boot in time" >&2; tail -20 "$log" >&2; exit 1; }
adb shell settings put global window_animation_scale 0 >/dev/null
adb shell settings put global transition_animation_scale 0 >/dev/null
adb shell settings put global animator_duration_scale 0 >/dev/null
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
"$@"
