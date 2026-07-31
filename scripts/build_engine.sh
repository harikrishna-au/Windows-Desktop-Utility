#!/usr/bin/env bash
#
# Builds the .NET engine.
#
# The shipping artefact is a NativeAOT win-x64 binary: no .NET runtime on the target machine and
# a cold start in the tens of milliseconds. NativeAOT cannot cross-compile, so on a non-Windows
# host this produces a runnable host-native build instead and says so plainly rather than
# emitting something that looks like a Windows release but is not.
#
# Usage: build_engine.sh [--debug] [--rid <runtime-id>] [--no-aot] [--out <dir>]

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

CONFIGURATION="Release"
RID=""
WANT_AOT=1
OUT_DIR=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --debug)   CONFIGURATION="Debug"; shift ;;
    --release) CONFIGURATION="Release"; shift ;;
    --rid)     RID="${2:?--rid needs a runtime identifier, e.g. win-x64}"; shift 2 ;;
    --no-aot)  WANT_AOT=0; shift ;;
    --out)     OUT_DIR="${2:?--out needs a directory}"; shift 2 ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)         fail "Unknown option '$1'. Try --help." ;;
  esac
done

ensure_dotnet

HOST_RID="$(host_rid)"
: "${RID:=win-x64}"
: "${OUT_DIR:=$DIST_DIR/engine/$RID}"

start=$(date +%s)
step "Engine $ENGINE_VERSION (contract v$CONTRACT_VERSION), $CONFIGURATION for $RID"
info "$(dotnet --version | sed 's/^/SDK /')"

# AOT compiles to native code with the host toolchain, so the target must be the host.
AOT=0
if (( WANT_AOT )); then
  if [[ "$RID" == "$HOST_RID" ]]; then
    AOT=1
  else
    warn "NativeAOT cannot cross-compile from $HOST_RID to $RID."
    note "Producing a self-contained single-file build instead. It runs, but its cold start and"
    note "size are not representative of the shipping artefact. Run this script on Windows, or in"
    note "CI on a windows-latest runner, for the real number."
  fi
fi

cd "$ENGINE_DIR"

step "Restoring"
dotnet restore --runtime "$RID" >/dev/null
ok "packages restored"

step "Building and publishing"
publish_args=(
  publish WinUtility.Engine/WinUtility.Engine.csproj
  --configuration "$CONFIGURATION"
  --runtime "$RID"
  --self-contained true
  --no-restore
  --output "$OUT_DIR"
  -p:PublishAot="$( ((AOT)) && echo true || echo false )"
)

if (( ! AOT )); then
  # Without AOT, a single trimmed file keeps the artefact close in shape to the AOT one.
  publish_args+=( -p:PublishSingleFile=true -p:PublishTrimmed=true -p:EnableCompressionInSingleFile=true )
fi

dotnet "${publish_args[@]}" | sed 's/^/    /'

EXE="$OUT_DIR/WinUtility.Engine"
[[ "$RID" == win-* ]] && EXE="$EXE.exe"
[[ -f "$EXE" ]] || fail "The publish step did not produce $EXE."

size="$(du -h "$EXE" | cut -f1 | tr -d ' ')"
ok "$EXE ($size, $( ((AOT)) && echo "NativeAOT" || echo "self-contained single file"))"

# A binary that cannot answer --print-contract is not usable by the UI, so this is checked here
# rather than being left for the test run to discover.
if [[ "$RID" == "$HOST_RID" ]]; then
  step "Verifying the published binary"
  reported="$("$EXE" --print-contract 2>&1 | sed -n 's/.*"contractVersion":"\([^"]*\)".*/\1/p')"
  [[ "$reported" == "$CONTRACT_VERSION" ]] ||
    fail "The binary reports contract v${reported:-<none>} but the build declares v$CONTRACT_VERSION."
  ok "serves contract v$reported"
else
  note "Skipping the smoke check: a $RID binary cannot run on $HOST_RID."
fi

printf '\n%sEngine build complete in %s%s\n' "$C_GREEN" "$(elapsed_since "$start")" "$C_RESET"
printf 'Artefact: %s\n' "$EXE"
