# Build map — brief T1–T7

This repository tracks the **Trial Task** deliverables, not an internal 9-stage plan.

| Brief | Work |
|-------|------|
| **T1** | Product shell, stdio IPC, versioned contract, cold start, DPI goldens |
| **T2** | Unelevated disk scan, in-engine tree, `disk.getChildren` paging, custom treemap, cancel |
| **T3** | AppX inventory + external metadata JSON + list UI with scopes |
| **T4** | Elevated complete removal (all users, deprovision, disable reinstatement) |
| **T5** | Restore point before removal; failure **blocks** removal |
| **T6** | Multi-pass secure delete, DnD/picker, confirmation, locked-file reporting |
| **T7** | Engine death recovery, no orphans, UAC decline returns to prior state |

Internal sequencing while building: T1 → T2 → T6 → T3 → T4/T5 scaffolding → Windows VM verification.
