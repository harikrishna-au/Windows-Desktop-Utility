# Windows VM handoff

Work that cannot accept on macOS. Complete on **Windows 11 24H2+** before submission.

## Machine setup

1. Windows 11 24H2 or later with at least one OEM-preinstalled AppX package.
2. Ability to create and delete local user profiles (T4 gate).
3. A volume ≥500 GB with realistic contents (T2 recording).
4. Snapshot the VM **before** T4 so the gate can be re-run.
5. .NET 8 SDK, Flutter stable with Windows desktop enabled.

## Build

```bat
scripts\build_engine.sh   REM or the Windows equivalent: publish win-x64 NativeAOT
scripts\build_flutter.sh  REM windows-x64
```

Confirm `dist/engine/win-x64/WinUtility.Engine.exe` is NativeAOT (no runtime dependency).

## Verification checklist

- [ ] Cold-start benchmark on Windows; paste numbers into T1 notes.
- [ ] T2 scan on a real volume; progressive treemap + drill ≥5 levels; screen recording.
- [ ] T3 AppX inventory: per-user vs provisioned vs both correct on stock packages.
- [ ] T5: disable System Protection → restore point fails → removal **blocked** (not warned).
- [ ] T4: remove Solitaire / Clipchamp / Bing News completely; create new user; package must not appear. Screen recording end-to-end.
- [ ] T6: drag-drop secure delete; locked file names the holding process.
- [ ] T7: decline UAC → prior state restored; kill engine mid-scan → banner + reconnect; kill UI → no orphan engine.
