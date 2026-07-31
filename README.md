# Strata — Windows Desktop Utility (Trial Task)

Foundation build for a Windows utility that scans storage, inventories packages, removes one package completely, and securely deletes files.

## Architecture (fixed)

- **Flutter UI** — unelevated, no privileged work, no Win32 from Dart.
- **.NET 8 NativeAOT engine** — all system work.
- **IPC** — framed JSON-RPC over stdio; named pipes only for elevated one-shots brokered by the unelevated engine.
- Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md).

## Deliverables (brief T1–T7)

| ID | Deliverable | Status |
|----|-------------|--------|
| T1 | Shell & IPC contract | Implemented |
| T2 | Disk scan & treemap | Implemented (unelevated walk) |
| T3 | Package inventory | Implemented (Windows AppX; fixture off-Windows) |
| T4 | Complete package removal | Scaffolded; verify on Windows VM |
| T5 | Restore point (blocking) | Scaffolded; verify on Windows VM |
| T6 | Secure delete | Implemented |
| T7 | Process failure handling | Implemented for non-UAC paths; UAC on VM |

## Build & test

```bash
./scripts/build.sh
./scripts/test.sh
./scripts/lint.sh
```

Requires .NET 8 SDK and Flutter. On macOS/Linux the engine builds host-native for tests; ship from Windows with NativeAOT `win-x64`.

## Docs

- [GETTING_STARTED.md](GETTING_STARTED.md)
- [docs/T1_SUBMISSION_NOTES.md](docs/T1_SUBMISSION_NOTES.md)
- [docs/WINDOWS_VM_HANDOFF.md](docs/WINDOWS_VM_HANDOFF.md)
