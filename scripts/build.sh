#!/usr/bin/env bash
#
# Builds both processes, in the order they depend on each other: the engine first, so the UI build
# can stage it next to the executable.
#
# Usage: build.sh [--debug] [--rid <runtime-id>] [--engine-only] [--ui-only]

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

ENGINE_ARGS=()
UI_ARGS=()
WANT_ENGINE=1
WANT_UI=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --debug)        ENGINE_ARGS+=(--debug); UI_ARGS+=(--debug); shift ;;
    --rid)          ENGINE_ARGS+=(--rid "${2:?--rid needs a runtime identifier}"); shift 2 ;;
    --no-aot)       ENGINE_ARGS+=(--no-aot); shift ;;
    --engine-only)  WANT_UI=0; shift ;;
    --ui-only)      WANT_ENGINE=0; shift ;;
    -h|--help)      sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)              fail "Unknown option '$1'. Try --help." ;;
  esac
done

start=$(date +%s)

printf '%s%sWinUtility %s — contract v%s%s\n\n' \
  "$C_BOLD" "$C_BLUE" "$ENGINE_VERSION" "$CONTRACT_VERSION" "$C_RESET"

if (( WANT_ENGINE )); then
  "$REPO_ROOT/scripts/build_engine.sh" "${ENGINE_ARGS[@]}"
  echo
fi

if (( WANT_UI )); then
  "$REPO_ROOT/scripts/build_flutter.sh" "${UI_ARGS[@]}"
  echo
fi

printf '%s%sBuild finished in %s%s\n' "$C_BOLD" "$C_GREEN" "$(elapsed_since "$start")" "$C_RESET"
printf 'Next: scripts/test.sh runs the unit, integration and benchmark suites.\n'
