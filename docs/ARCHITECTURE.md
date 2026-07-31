# Architecture

Strata is a Windows desktop utility with a fixed two-process architecture. Deviating from it fails the brief.

## Processes

| Process | Role |
|---------|------|
| **Flutter UI** | Entire interface. Owns the engine lifecycle. Unelevated for its whole lifetime. No privileged work, no Windows API calls, no filesystem enumeration, no platform channels. |
| **.NET 8 engine** | Headless NativeAOT binary. All scanning, enumeration, and system modification. |

The UI is the parent. It spawns the unelevated engine over **stdio JSON-RPC** (length-prefixed frames). Localhost HTTP is forbidden.

## Elevation

Scanning and inventory run unelevated. Privileged operations (complete package removal, restore-point creation when required by the OS) spawn a **second, elevated engine instance** through UAC for that operation only. The unelevated engine brokers the elevated one-shot over a **named pipe** — the UI never opens a pipe or calls Win32 itself. The app never relaunches elevated and never asks for elevation at startup.

## IPC contract

Versioned `MAJOR.MINOR` JSON-RPC. Handlers register into a shared `RpcRouter`. New operations land as additive methods under `disk.*`, `packages.*`, `files.*`, and `system.*` without rewriting framing, handshake, or the UI client core. See [IPC_CONTRACT.md](IPC_CONTRACT.md).

## T7 failure modes

| Failure | Behaviour |
|---------|-----------|
| Engine dies mid-operation | UI detects disconnect, keeps the shell, shows a recovery banner, offers reconnect. |
| UI exits | Stdin EOF ends the engine; graceful shutdown is preferred; suites assert no orphans. |
| User declines UAC | Elevated one-shot fails with a structured error; UI returns to its prior state. |

## T2 scan decision

Scanning is **unelevated recursive walk** of allocated sizes. Reading the NTFS MFT would be faster but requires elevation, which §2.3 forbids for scanning. The tree lives in engine memory and is queried by level (`disk.getChildren`); the full tree is never serialised across IPC.
