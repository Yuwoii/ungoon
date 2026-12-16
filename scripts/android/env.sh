# Source me. Android toolchain paths: on the NUC everything lives on the data disk, elsewhere the caller's
# JAVA_HOME / ANDROID_HOME are used (GitHub runners set both).
ANDROID_ROOT_DIR="${UNGOON_ANDROID_ROOT:-/mnt/data/ungoon/android}"
if [ -d "$ANDROID_ROOT_DIR/sdk" ]; then
  export ANDROID_ROOT_DIR JAVA_HOME="$ANDROID_ROOT_DIR/jdk"
  export ANDROID_HOME="$ANDROID_ROOT_DIR/sdk" ANDROID_SDK_ROOT="$ANDROID_ROOT_DIR/sdk"
  export GRADLE_USER_HOME="$ANDROID_ROOT_DIR/gradle" ANDROID_USER_HOME="$ANDROID_ROOT_DIR/user"
  export ANDROID_EMULATOR_HOME="$ANDROID_ROOT_DIR/user" ANDROID_AVD_HOME="$ANDROID_ROOT_DIR/avd"
  export PATH="$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
  UNGOON_HEAVY_LOCK="$ANDROID_ROOT_DIR/heavy.lock"
else
  UNGOON_HEAVY_LOCK="${TMPDIR:-/tmp}/ungoon-android-heavy.lock"
fi
export UNGOON_HEAVY_LOCK
# Low priority and first in line for the OOM killer: the build machine also runs other services.
ungoon_polite() {
  if command -v choom >/dev/null; then nice -n 10 choom -n 800 -- "$@"; else nice -n 10 "$@"; fi
}
