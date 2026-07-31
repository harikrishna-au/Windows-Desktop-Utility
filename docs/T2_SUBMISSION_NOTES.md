# T2 — Disk scan & visualization — Notes

## Elevation decision

Scanning runs **unelevated** (recursive directory walk). Reading the NTFS Master File Table would be substantially faster (~30×) but requires elevation, which §2.3 forbids for scanning. This build accepts the slower path to stay inside the architecture.

## Paging

The engine holds the full tree in memory. The UI requests children of a single node via `disk.getChildren` (sorted, bounded, max 500). The complete tree is never serialised across IPC.

## Progressive fill

`disk.startScan` returns immediately. `ScanProgress` / `ScanComplete` events stream while the walk runs; the treemap refreshes as children become available. Cancel maps to cooperative `CancellationToken` cancellation that stops the walk.
