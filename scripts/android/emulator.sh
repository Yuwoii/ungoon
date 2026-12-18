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
# avdmanager before cmdline-tools 22 (GitHub's runner image ships 12.0) writes target=android-0 for minor-versioned
# images such as android-37.0. The emulator then runs the image with the wrong feature set: every screencap aborts
# ('!rcEnc->featureInfo()->hasReadColorBufferDma' in mapper.ranchu) and SurfaceFlinger's region sampling can crash
# the whole system. Write the image's own level back.
want="target=android-$(sed -n 's/^AndroidVersion.ApiLevel=//p' "$ANDROID_HOME/${image//;//}/source.properties")"
for f in "$ANDROID_AVD_HOME/$name.ini" "$ANDROID_AVD_HOME/$name.avd/config.ini"; do
  grep -qx "$want" "$f" || { echo "AVD $name: $(grep '^target=' "$f" || echo 'no target') -> $want ($f)" >&2
    sed -i '/^target=/d' "$f"; echo "$want" >>"$f"; }
done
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
# The suites judge the screen by its pixels: a screencap that fails would turn every check into a false result.
# Right after boot the display may not be ready yet (seen on API 35 runners): retry for up to a minute.
shot=0
for _ in $(seq 30); do shot="$(adb exec-out screencap 2>/dev/null | wc -c)"; [ "$shot" -gt 1000000 ] && break; sleep 2; done
[ "$shot" -gt 1000000 ] || { echo "screencap broken on this emulator ($shot bytes): $(adb exec-out screencap 2>&1 | head -c 200)" >&2; exit 1; }
# On API 35 runners adb can drop the device for a moment after boot ("device offline"): wait until it answers
# three times in a row before the command starts.
ok=0
for _ in $(seq 60); do
  if [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; then ok=$((ok + 1)); [ "$ok" -ge 3 ] && break
  else ok=0; adb reconnect offline >/dev/null 2>&1 || true; fi
  sleep 1
done
[ "$ok" -ge 3 ] || { echo "emulator does not answer steadily over adb" >&2; exit 1; }
"$@"
