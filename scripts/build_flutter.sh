#!/usr/bin/env bash
#
# Builds the Flutter UI and stages the engine next to it.
#
# The target is windows-x64. On a non-Windows host `flutter build windows` is unavailable, so the
# script builds for the host instead — enough to run and debug the UI and the full IPC path
# locally — and reports which of the two it did.
#
# Usage: build_flutter.sh [--debug] [--profile] [--no-engine]

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

MODE="release"
STAGE_ENGINE=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --debug)      MODE="debug"; shift ;;
    --profile)    MODE="profile"; shift ;;
    --release)    MODE="release"; shift ;;
    --no-engine)  STAGE_ENGINE=0; shift ;;
    -h|--help)    sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)            fail "Unknown option '$1'. Try --help." ;;
  esac
done

ensure_flutter

start=$(date +%s)
step "Flutter UI ($MODE)"
info "$(flutter --version | head -n 1)"

cd "$UI_DIR"

step "Resolving packages"
flutter pub get >/dev/null
ok "packages resolved"

TARGET_PLATFORM=""
BUNDLE_DIR=""

if is_windows_host; then
  TARGET_PLATFORM="windows"
  BUNDLE_DIR="$UI_DIR/build/windows/x64/runner/${MODE^}"
else
  warn "Windows desktop binaries can only be produced on Windows."

  # win_utility_ui carries only the windows/ runner, because that is the only target that ships.
  # Where a host runner exists it is built, since a running app is worth more than a compile check;
  # otherwise the Dart is compiled on its own so a broken UI still fails here rather than later.
  case "$(uname -s)" in
    Darwin) [[ -d "$UI_DIR/macos" ]] && { TARGET_PLATFORM="macos"; BUNDLE_DIR="$UI_DIR/build/macos/Build/Products/${MODE^}"; } ;;
    *)      [[ -d "$UI_DIR/linux" ]] && { TARGET_PLATFORM="linux"; BUNDLE_DIR="$UI_DIR/build/linux/x64/$MODE/bundle"; } ;;
  esac

  if [[ -n "$TARGET_PLATFORM" ]]; then
    note "Building the $TARGET_PLATFORM shell instead, so the UI stays runnable on this host."
  else
    note "No host runner in this project, so the Dart is compiled without linking a desktop shell."
    note "Add one with 'flutter create --platforms=macos .' if you want to run the UI here."
  fi
  note "Run this script on Windows, or in CI on a windows-latest runner, for the shipping build."
fi

if [[ -n "$TARGET_PLATFORM" ]]; then
  step "Building $TARGET_PLATFORM ($MODE)"
  flutter build "$TARGET_PLATFORM" "--$MODE" 2>&1 | sed 's/^/    /'
  ok "$TARGET_PLATFORM $MODE build complete"
else
  step "Compiling the Dart sources"
  flutter build bundle 2>&1 | sed 's/^/    /'
  ok "UI sources compile"
fi

# The engine ships beside the UI executable, which is the first location EngineLocator searches.
if (( STAGE_ENGINE )) && [[ -n "$BUNDLE_DIR" ]]; then
  step "Staging the engine beside the UI"

  engine_rid="$(host_rid)"
  is_windows_host && engine_rid="win-x64"
  staged_engine="$DIST_DIR/engine/$engine_rid/WinUtility.Engine"
  is_windows_host && staged_engine="$staged_engine.exe"

  if [[ -f "$staged_engine" ]]; then
    if [[ -d "$BUNDLE_DIR" ]]; then
      # A subdirectory rather than the bundle root: EngineLocator looks in both, and keeping the
      # engine separate makes it obvious in a shipped folder which process is which.
      mkdir -p "$BUNDLE_DIR/engine"
      cp "$staged_engine" "$BUNDLE_DIR/engine/"
      ok "engine staged in $BUNDLE_DIR/engine"
    else
      warn "Could not find the build output at $BUNDLE_DIR; skipping the engine copy."
    fi
  else
    warn "No published engine at $staged_engine."
    note "Run scripts/build_engine.sh first, or scripts/build.sh to do both in order."
  fi
fi

printf '\n%sUI build complete in %s%s\n' "$C_GREEN" "$(elapsed_since "$start")" "$C_RESET"
[[ -n "$BUNDLE_DIR" && -d "$BUNDLE_DIR" ]] && printf 'Bundle: %s\n' "$BUNDLE_DIR"
exit 0
