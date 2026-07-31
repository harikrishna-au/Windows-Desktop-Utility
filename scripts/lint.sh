#!/usr/bin/env bash
#
# Static analysis for both codebases, plus the drift check that keeps them honest.
#
# Both sides treat warnings as errors, so "lint" here means the same standard the build enforces
# rather than an advisory pass.
#
# Usage: lint.sh [--fix]

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

FIX=0
[[ "${1:-}" == "--fix" ]] && FIX=1

ensure_dotnet
ensure_flutter

start=$(date +%s)
FAILURES=()

record() {
  local name="$1" status="$2"
  if (( status == 0 )); then ok "$name"; else
    printf '%sfail%s %s\n' "$C_RED" "$C_RESET" "$name" >&2
    FAILURES+=("$name")
  fi
}

if (( FIX )); then
  step "Formatting"
  ( cd "$ENGINE_DIR" && dotnet format --verbosity quiet ) && ok "C# formatted"
  ( cd "$UI_DIR" && dart format --line-length 100 lib test >/dev/null ) && ok "Dart formatted"
  echo
fi

step "C# analysers (warnings are errors)"
set +e
( cd "$ENGINE_DIR" && dotnet build --configuration Release --nologo -v quiet ) 2>&1 | sed 's/^/    /'
record "engine analysers" "${PIPESTATUS[0]}"
set -e

step "C# formatting"
set +e
( cd "$ENGINE_DIR" && dotnet format --verify-no-changes --verbosity quiet ) 2>&1 | sed 's/^/    /'
record "engine formatting" "${PIPESTATUS[0]}"
set -e

step "Dart analyser"
set +e
( cd "$UI_DIR" && flutter analyze ) 2>&1 | sed 's/^/    /'
record "UI analyser" "${PIPESTATUS[0]}"
set -e

step "Dart formatting"
set +e
( cd "$UI_DIR" && dart format --line-length 100 --output none --set-exit-if-changed lib test ) \
  2>&1 | sed 's/^/    /'
record "UI formatting" "${PIPESTATUS[0]}"
set -e

# The two languages each hold a copy of the contract vocabulary. Nothing but a check stops them
# drifting, and drift here is exactly the class of bug that shows up as a mysterious runtime
# error months later.
step "Contract drift between the engine and the UI"
set +e
( cd "$UI_DIR" && flutter test test/integration/ipc_e2e_test.dart --plain-name 'contract conformance' ) \
  2>&1 | sed 's/^/    /'
record "contract conformance" "${PIPESTATUS[0]}"
set -e

echo
if (( ${#FAILURES[@]} == 0 )); then
  printf '%s%sClean in %s%s\n' "$C_BOLD" "$C_GREEN" "$(elapsed_since "$start")" "$C_RESET"
  exit 0
fi

printf '%s%d check(s) failed:%s\n' "$C_RED" "${#FAILURES[@]}" "$C_RESET"
printf '  - %s\n' "${FAILURES[@]}"
(( FIX )) || printf '\nMany of these are mechanical; try scripts/lint.sh --fix.\n'
exit 1
