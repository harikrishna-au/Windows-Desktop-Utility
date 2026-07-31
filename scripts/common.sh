#!/usr/bin/env bash
# Shared helpers for the build and test scripts. Sourced, never executed.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENGINE_DIR="$REPO_ROOT/engine"
UI_DIR="$REPO_ROOT/flutter_ui"
DIST_DIR="$REPO_ROOT/dist"

if [[ -t 1 ]]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_BLUE=$'\033[34m'
else
  C_RESET=""; C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""
fi

step()  { printf '%s==>%s %s%s%s\n' "$C_BLUE" "$C_RESET" "$C_BOLD" "$*" "$C_RESET"; }
info()  { printf '    %s\n' "$*"; }
note()  { printf '    %s%s%s\n' "$C_DIM" "$*" "$C_RESET"; }
warn()  { printf '%s warn%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
ok()    { printf '%s  ok%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
fail()  { printf '%sfail%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }

# Reads a property out of engine/Directory.Build.props so versions have exactly one home.
build_property() {
  local name="$1"
  sed -n "s#.*<$name>\(.*\)</$name>.*#\1#p" "$ENGINE_DIR/Directory.Build.props" | head -n 1
}

ENGINE_VERSION="$(build_property EngineVersion)"
CONTRACT_VERSION="$(build_property IpcContractVersion)"

host_rid() {
  local arch
  arch="$(uname -m)"
  case "$arch" in
    arm64|aarch64) arch="arm64" ;;
    x86_64|amd64)  arch="x64" ;;
  esac

  case "$(uname -s)" in
    Darwin)                   echo "osx-$arch" ;;
    Linux)                    echo "linux-$arch" ;;
    MINGW*|MSYS*|CYGWIN*)     echo "win-$arch" ;;
    *)                        echo "unknown" ;;
  esac
}

is_windows_host() { [[ "$(host_rid)" == win-* ]]; }

# The .NET SDK may be a local install rather than on PATH.
ensure_dotnet() {
  if command -v dotnet >/dev/null 2>&1; then
    return
  fi
  if [[ -x "$HOME/.dotnet/dotnet" ]]; then
    export PATH="$HOME/.dotnet:$PATH"
    export DOTNET_ROOT="$HOME/.dotnet"
    return
  fi
  fail "The .NET SDK was not found. Install .NET 8 (https://dotnet.microsoft.com/download) and retry."
}

ensure_flutter() {
  command -v flutter >/dev/null 2>&1 ||
    fail "Flutter was not found on PATH. Install it (https://docs.flutter.dev/get-started/install) and retry."
}

# Prints a duration in a form worth reading, given every script reports its own timing.
elapsed_since() {
  local start="$1"
  local seconds=$(( $(date +%s) - start ))
  if (( seconds < 60 )); then
    printf '%ds' "$seconds"
  else
    printf '%dm%02ds' $(( seconds / 60 )) $(( seconds % 60 ))
  fi
}
