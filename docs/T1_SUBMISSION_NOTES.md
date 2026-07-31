# T1 — Shell & IPC Contract — Submission Notes

## Deliverable

- Flutter Windows desktop shell (product name **Strata**): single resizable window, sidebar navigation, designed empty/startup/failure states.
- .NET 8 engine with framed JSON-RPC over stdio (UI ↔ unelevated engine). Named pipes retained for the elevated broker only.
- Versioned message contract from day one (`docs/IPC_CONTRACT.md`, `--print-contract` drift check).

## Cold start (measured on macOS host-native engine build)

Measured by `flutter_ui/test/integration/cold_start_benchmark_test.dart` (12 consecutive runs):

| Phase | p50 | p95 |
|-------|-----|-----|
| Spawn to ready line | ~38 ms | ~44 ms |
| Open channel | ~0 ms | ~0.2 ms |
| Handshake | ~22 ms | ~23 ms |
| **Total interactive** | **~60 ms** | **~66 ms** |

Budget: under 3 seconds including engine spawn. Windows NativeAOT numbers will be recorded on the VM; the same harness applies.

## Display scaling

Golden captures at device pixel ratios 1.0 / 1.25 / 1.5 (`test/golden/shell_golden_test.dart`). Layout uses logical pixels and a fixed type/spacing scale.

## Contract shape (why it survives T2–T6)

- Namespaced methods (`engine.*`, `disk.*`, `packages.*`, `files.*`, `system.*`).
- Single notification channel `engine.event` with a `type` discriminator.
- Capabilities list in the handshake for feature discovery without MAJOR bumps.
- Reserved application error codes (`ElevationRequired`, `OperationCancelled`, …).
- Modules register into `RpcRouter`; framing and session lifecycle stay untouched.

## T2 elevation conflict (preview)

**Resolution: unelevated recursive enumeration.** Scanning must remain unelevated per §2.3. MFT-direct reads would need elevation and are rejected for the scan path. Trade-off (~30× slower than elevated MFT) is accepted; progressive streaming and level paging keep the UI responsive. Full reasoning will ship with the T2 notes.
