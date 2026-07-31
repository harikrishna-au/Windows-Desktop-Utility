# Getting Started — Quick Navigation Guide

## 📍 Start Here

You have a complete 9-stage build plan. This document helps you navigate the docs and start building.

---

## 🎯 First Things First

1. **Read this:** [README.md](README.md) — 10 min overview
2. **Understand the structure:** [BUILD_STAGES.md](BUILD_STAGES.md) — stages, timeline, dependencies
3. **Review the folder layout:** [PROJECT_STRUCTURE.txt](PROJECT_STRUCTURE.txt) — where every file goes
4. **Deep dive architecture:** [ARCHITECTURE.md](ARCHITECTURE.md) ← Start here for actual build

---

## 📚 Document Map

### 🔴 High Priority (Read First)
| Document | Read When | Time |
|----------|-----------|------|
| [README.md](README.md) | Starting | 10 min |
| [BUILD_STAGES.md](BUILD_STAGES.md) | Planning your work | 20 min |
| [PROJECT_STRUCTURE.txt](PROJECT_STRUCTURE.txt) | Setting up folders | 5 min |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Before coding | 15 min |

### 🟡 Medium Priority (During Build)
| Document | Use For | Stages |
|----------|---------|--------|
| [DESIGN_GUIDE.md](DESIGN_GUIDE.md) | Building UI components | 2, 4, 8 |
| [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md) | IPC messaging | 1, 3, 5, 6, 7 |
| [docs/ELEVATION_STRATEGY.md](docs/ELEVATION_STRATEGY.md) | UAC elevation | 6, 7 |
| [docs/SCANNING_STRATEGY.md](docs/SCANNING_STRATEGY.md) | Disk scanning design | 3 |
| [docs/TESTING_GUIDE.md](docs/TESTING_GUIDE.md) | Testing approach | 9 |

### 🟢 Reference (As Needed)
| Document | Use For |
|----------|---------|
| [docs/API_REFERENCE.md](docs/API_REFERENCE.md) | Engine API details |
| [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | When stuck |
| [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) | Design token details |

---

## 🚀 Stage-by-Stage Guide

### Stage 1: Architecture & IPC (2-3 days)
**Read:**
- [ARCHITECTURE.md](ARCHITECTURE.md) — overall design
- [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md) — message format

**Build:**
- Flutter project shell (lib/core/ipc/ipc_client.dart)
- .NET engine shell (Program.cs, IPC server)
- Named pipe communication test

**Deliverable:** IPC connection working, v1.0 message contract documented

---

### Stage 2: Design System (3-4 days)
**Read:**
- [DESIGN_GUIDE.md](DESIGN_GUIDE.md) — spacing, typography, colors
- [README.md](README.md) — design references (CleanMyMac X, DaisyDisk, Linear)

**Build:**
- Design tokens (flutter_ui/lib/config/theme.dart)
- Component library (flutter_ui/lib/presentation/widgets/common/)
- State UI (empty, loading, error, partial)

**Deliverable:** Reusable button, card, list item, modal, loader components

---

### Stage 3: Disk Scanning (4-5 days)
**Read:**
- [docs/SCANNING_STRATEGY.md](docs/SCANNING_STRATEGY.md) — unelevated vs. elevated trade-off
- [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md) — scan message schema

**Build:**
- Volume enumerator (engine/DirectoryScanner.cs)
- Progressive streaming (scan results stream as progress)
- Tree data structure (engine/TreeBuilder.cs)
- Query API with pagination (engine/QueryEngine.cs)

**Deliverable:** Scan 500GB+ volume, stream results, cancel mid-scan

---

### Stage 4: Treemap Visualization (3-4 days)
**Read:**
- [DESIGN_GUIDE.md](DESIGN_GUIDE.md) — visualization standards
- README.md — DaisyDisk design reference

**Build:**
- Custom Canvas treemap painter (flutter_ui/lib/presentation/widgets/)
- Drill-down navigation (track selected node path)
- Breadcrumb component (show drill path)
- Hover tooltips

**Deliverable:** Render 10K+ nodes, drill to 5+ levels, smooth transitions

---

### Stage 5: Package Inventory (3-4 days)
**Read:**
- [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md) — package enumeration messages
- README.md — list density design pattern

**Build:**
- AppX enumeration (engine/PackageEnumerator.cs)
- Scope detection (user/provisioned/both logic)
- Package metadata schema (assets/data/packages_metadata.json)
- Package list UI (flutter_ui/lib/presentation/screens/packages_screen.dart)

**Deliverable:** Enumerate 50+ packages, external metadata, scope-aware display

---

### Stage 6: Secure File Deletion (2-3 days)
**Read:**
- [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md) — deletion messages
- [docs/ELEVATION_STRATEGY.md](docs/ELEVATION_STRATEGY.md) — UAC flow

**Build:**
- File picker UI (folder browser, multi-select)
- Secure deletion engine (engine/SecureDeleter.cs)
- UAC elevation wrapper
- Confirmation dialog (prevent accidents)

**Deliverable:** Select files, confirm deletion, secure wipe, UAC once only

---

### Stage 7: Package Removal (2-3 days)
**Read:**
- [docs/ELEVATION_STRATEGY.md](docs/ELEVATION_STRATEGY.md) — elevation flow
- [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md) — removal messages

**Build:**
- Package removal engine (engine/PackageRemover.cs)
- Scope-aware removal (user, provisioned, both)
- UAC elevation flow (spawn elevated instance)
- Confirmation dialog with rollback info

**Deliverable:** Remove 1 target package, all scopes, clean error handling

---

### Stage 8: Error Handling (2-3 days)
**Read:**
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) — error categories
- [ARCHITECTURE.md](ARCHITECTURE.md) — error handling patterns

**Build:**
- Error state UI (flutter_ui/lib/presentation/widgets/states/error_state.dart)
- Error boundaries (catch and display errors)
- Logging system (engine side & UI side)
- Recovery mechanisms (reconnect, retry, clear)

**Deliverable:** No silent failures, all errors shown to user with recovery option

---

### Stage 9: Testing & Polish (3-4 days)
**Read:**
- [docs/TESTING_GUIDE.md](docs/TESTING_GUIDE.md) — test procedures
- [README.md](README.md) — performance targets

**Build:**
- DPI scaling tests (100%, 125%, 150%)
- Cold start measurement (<3s target)
- Performance benchmarks (scan speed, memory)
- Accessibility audit (keyboard nav, screen reader)
- Integration test suite

**Deliverable:** All systems working end-to-end, performance targets met

---

## 📋 Pre-Build Checklist

Before you start Stage 1, confirm you have:

- [ ] Flutter SDK installed (`flutter --version`)
- [ ] .NET 8 SDK installed (`dotnet --version`)
- [ ] NativeAOT workload available (`dotnet workload list`)
- [ ] Visual Studio 2022 or VS Code with C# extension
- [ ] Git for version control
- [ ] Windows 10/11 machine for testing
- [ ] All folders created per PROJECT_STRUCTURE.txt
- [ ] This README & BUILD_STAGES.md reviewed

---

## 🔄 Building in Parallel

Once Stage 2 is done, you can work in parallel:

**After Stage 2:**
- Stage 3 & 4 can happen simultaneously (disk scan + treemap rendering)
- Stage 5 can start independently (package enumeration)
- Stages 6 & 7 can start (file/package removal UI)

**Critical Path:** Stages 1 → 2 → then everything else in parallel → Stage 9

---

## 🎨 Design Quick Reference

### Spacing Scale
```
8px  → component internal
16px → standard gap
24px → section gap
32px → major gap
```

### Typography Hierarchy
```
Display: 32px bold    (page titles)
Headline: 24px bold   (section titles)
Body: 14px regular    (content)
Caption: 12px regular (metadata)
```

### Colors (Light Mode)
```
Foreground: #1A1A1A
Background: #F5F5F5
Accent: [brand blue TBD]
Status: Green/Red/Orange/Gray
```

See **[DESIGN_GUIDE.md](DESIGN_GUIDE.md)** for complete system.

---

## 💻 Build Commands Reference

```bash
# Setup
flutter pub get
dotnet restore

# Development
flutter run -d windows              # Hot-reload Flutter
cd engine && dotnet run             # Run engine standalone

# Testing
./scripts/test.sh                   # All tests
./scripts/test.sh --performance     # Performance only

# Build
./scripts/build.sh                  # Build both platforms
./scripts/build_flutter.sh
./scripts/build_engine.sh

# Release
./scripts/package_release.sh        # Create artifacts
```

---

## 📞 When You Get Stuck

1. **IPC not connecting?** → [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md)
2. **Scan too slow?** → [docs/SCANNING_STRATEGY.md](docs/SCANNING_STRATEGY.md)
3. **UI doesn't look right?** → [DESIGN_GUIDE.md](DESIGN_GUIDE.md)
4. **Elevation flow broken?** → [docs/ELEVATION_STRATEGY.md](docs/ELEVATION_STRATEGY.md)
5. **Random errors?** → [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
6. **Don't know where to start?** → Read [ARCHITECTURE.md](ARCHITECTURE.md) again

---

## ✅ Success Criteria Summary

### Architecture ✅
- Two processes (Flutter UI + .NET Engine)
- IPC over named pipes (no localhost)
- Elevation only on demand
- Message contract v1.0 documented

### Interface ✅
- Matches CleanMyMac X / DaisyDisk polish
- All state variants designed
- Consistent spacing, typography, colors
- DPI scaling verified (100%, 125%, 150%)

### Features ✅
- Disk scanning with progressive treemap
- Package enumeration with scope detection
- Package removal (all scopes)
- Secure file deletion
- Error handling (no silent failures)

### Performance ✅
- Cold start <3 seconds
- Scan progress visible <2 seconds
- Treemap drill <100ms per level
- Handles 1M+ files

### Quality ✅
- All tests passing
- No crashes or silent failures
- Keyboard navigation complete
- Screen reader compatible
- Memory efficient

---

## 📖 Document Index

**Core Documents:**
- README.md (overview)
- BUILD_STAGES.md (timeline & plan)
- PROJECT_STRUCTURE.txt (folder layout)
- ARCHITECTURE.md (technical design)
- GETTING_STARTED.md (this file)

**Design & UI:**
- DESIGN_GUIDE.md (design tokens & patterns)
- docs/DESIGN_SYSTEM.md (detailed design specs)

**Technical Deep-Dives:**
- docs/IPC_CONTRACT.md (message schema)
- docs/ELEVATION_STRATEGY.md (UAC flow)
- docs/SCANNING_STRATEGY.md (scan performance)
- docs/API_REFERENCE.md (engine API)

**Testing & Ops:**
- docs/TESTING_GUIDE.md (test procedures)
- docs/TROUBLESHOOTING.md (known issues)

---

## 🎯 Next Steps

1. **Read [README.md](README.md)** (10 min)
2. **Review [BUILD_STAGES.md](BUILD_STAGES.md)** (20 min)
3. **Create folder structure** from [PROJECT_STRUCTURE.txt](PROJECT_STRUCTURE.txt) (5 min)
4. **Read [ARCHITECTURE.md](ARCHITECTURE.md)** (15 min)
5. **Start Stage 1** — create Flutter + .NET shells, establish IPC

---

**Ready?** Open [ARCHITECTURE.md](ARCHITECTURE.md) and start Stage 1.

Good luck! 🚀

