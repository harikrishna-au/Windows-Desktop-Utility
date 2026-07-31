# Documentation Index — What to Read When

## 📖 All Documents at a Glance

### 🔴 START HERE (Essential)

| File | Purpose | Time | When to Read |
|------|---------|------|--------------|
| [README.md](README.md) | Project overview, quick start, architecture intro | 10 min | First thing |
| [BUILD_STAGES.md](BUILD_STAGES.md) | 9-stage plan with timelines & dependencies | 20 min | Before you start building |
| [GETTING_STARTED.md](GETTING_STARTED.md) | Quick navigation guide | 5 min | Lost or starting a new stage |
| [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md) | Scoring criteria for each stage | 10 min | When doing quality gate check |

### 🟡 CORE BUILD DOCS (Read Before Each Stage)

| File | Stages | Purpose | Time |
|------|--------|---------|------|
| [ARCHITECTURE.md](ARCHITECTURE.md) | 1, 3, 5, 6, 7 | Technical deep-dive, design decisions | 15 min |
| [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md) | 1, 3, 5, 6, 7 | Message schemas & versioning | 15 min |
| [DESIGN_GUIDE.md](DESIGN_GUIDE.md) | 2, 4, 8 | Design tokens, components, patterns | 20 min |
| [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) | 2, 4 | Detailed design specs | 20 min |

### 🟢 TECHNICAL REFERENCES (As Needed)

| File | Stages | Purpose | When to Use |
|------|--------|---------|------------|
| [docs/ELEVATION_STRATEGY.md](docs/ELEVATION_STRATEGY.md) | 6, 7 | UAC elevation flow & design | Implementing Stage 6 or 7 |
| [docs/SCANNING_STRATEGY.md](docs/SCANNING_STRATEGY.md) | 3 | Unelevated vs. elevated scanning trade-off | Starting Stage 3 |
| [docs/TESTING_GUIDE.md](docs/TESTING_GUIDE.md) | 9 | Testing procedures & checklists | Starting Stage 9 |
| [docs/API_REFERENCE.md](docs/API_REFERENCE.md) | All | Engine API documentation | Debugging IPC issues |
| [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | All | Known issues & solutions | When stuck |

### 📋 PROJECT STRUCTURE

| File | Purpose |
|------|---------|
| [PROJECT_STRUCTURE.txt](PROJECT_STRUCTURE.txt) | Complete folder layout & file organization |
| [DOCUMENTATION_INDEX.md](DOCUMENTATION_INDEX.md) | This file — document index |

---

## 📚 Reading Guides

### I'm Starting the Project
1. [README.md](README.md) — 10 min overview
2. [BUILD_STAGES.md](BUILD_STAGES.md) — 20 min timeline
3. [PROJECT_STRUCTURE.txt](PROJECT_STRUCTURE.txt) — 5 min folder setup
4. [ARCHITECTURE.md](ARCHITECTURE.md) — 15 min technical design
5. **Start Stage 1** → Follow stage guide in [GETTING_STARTED.md](GETTING_STARTED.md)

### I'm Starting a Specific Stage
1. Open [GETTING_STARTED.md](GETTING_STARTED.md) → Find your stage
2. Read "Read:" documents listed
3. Follow "Build:" checklist
4. Review "Deliverable:" section
5. Before finishing → Check [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md) for your stage

### I'm Finishing the Project
1. Review [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md) → "Overall Project Scoring"
2. Check [docs/TESTING_GUIDE.md](docs/TESTING_GUIDE.md) → Run full test suite
3. Verify [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) → Polish UI
4. Prepare submission notes (see below)

### I'm Stuck
1. Check [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) → "Common Issues"
2. Find your specific problem
3. If not found → Check specific stage in [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md)

---

## 🗂️ Document Organization

### By Topic

**Architecture & Design:**
- [ARCHITECTURE.md](ARCHITECTURE.md) — overall design
- [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) — design tokens
- [DESIGN_GUIDE.md](DESIGN_GUIDE.md) — component library

**IPC & Communication:**
- [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md) — message schemas
- [ARCHITECTURE.md](ARCHITECTURE.md) — IPC overview

**Privilege & Security:**
- [docs/ELEVATION_STRATEGY.md](docs/ELEVATION_STRATEGY.md) — UAC flow
- [docs/SCANNING_STRATEGY.md](docs/SCANNING_STRATEGY.md) — privilege trade-offs

**Testing & Quality:**
- [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md) — scoring criteria
- [docs/TESTING_GUIDE.md](docs/TESTING_GUIDE.md) — test procedures
- [BUILD_STAGES.md](BUILD_STAGES.md) — quality gates

**API & Reference:**
- [docs/API_REFERENCE.md](docs/API_REFERENCE.md) — engine API
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) — known issues

### By Stage

**Stage 1: Architecture & IPC**
- Primary: [ARCHITECTURE.md](ARCHITECTURE.md), [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md)
- Also: [README.md](README.md) section "Architecture Overview"

**Stage 2: Design System**
- Primary: [DESIGN_GUIDE.md](DESIGN_GUIDE.md), [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md)
- Also: [README.md](README.md) section "Interface Standards"

**Stage 3: Disk Scanning**
- Primary: [docs/SCANNING_STRATEGY.md](docs/SCANNING_STRATEGY.md), [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md)
- Also: [ARCHITECTURE.md](ARCHITECTURE.md) section "Two-Process Model"

**Stage 4: Treemap Visualization**
- Primary: [DESIGN_GUIDE.md](DESIGN_GUIDE.md), [README.md](README.md) design references
- Also: [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md)

**Stage 5: Package Inventory**
- Primary: [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md), [DESIGN_GUIDE.md](DESIGN_GUIDE.md)
- Also: [docs/SCANNING_STRATEGY.md](docs/SCANNING_STRATEGY.md) metadata section

**Stage 6: File Deletion**
- Primary: [docs/ELEVATION_STRATEGY.md](docs/ELEVATION_STRATEGY.md), [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md)
- Also: [DESIGN_GUIDE.md](DESIGN_GUIDE.md) dialog patterns

**Stage 7: Package Removal**
- Primary: [docs/ELEVATION_STRATEGY.md](docs/ELEVATION_STRATEGY.md), [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md)
- Also: Same as Stage 5 for package enumeration

**Stage 8: Error Handling**
- Primary: [DESIGN_GUIDE.md](DESIGN_GUIDE.md) error states, [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
- Also: [ARCHITECTURE.md](ARCHITECTURE.md) error handling section

**Stage 9: Testing & Polish**
- Primary: [docs/TESTING_GUIDE.md](docs/TESTING_GUIDE.md), [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md) Stage 9
- Also: [README.md](README.md) performance targets

---

## 📖 How to Use Each Document

### [README.md](README.md)
**Read:** First time only  
**Reference:** When you need quick context  
**Contains:**
- Project overview & architecture intro
- Quick start & build commands
- Design standards & references
- Performance targets
- Submission criteria

**Use case:** "What is this project?" or "How do I build it?"

### [BUILD_STAGES.md](BUILD_STAGES.md)
**Read:** Before starting, before each stage  
**Reference:** When planning your work  
**Contains:**
- Complete 9-stage plan
- Dependencies & parallelization
- Timelines & durations
- Objectives & deliverables per stage
- Quality gates & success criteria

**Use case:** "What do I do next?" or "How long will this take?"

### [GETTING_STARTED.md](GETTING_STARTED.md)
**Read:** When starting a stage  
**Reference:** Quick navigation  
**Contains:**
- Document map by priority
- Stage-by-stage guide
- Build commands reference
- When-you-get-stuck guide

**Use case:** "I'm starting Stage 3, what do I read?"

### [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md)
**Read:** Before finishing each stage  
**Reference:** Quality gate check  
**Contains:**
- Scoring framework (5-point scale)
- Per-stage success criteria
- Quality gates & hard fails
- Overall project scoring
- Submission requirements

**Use case:** "Is this stage done?" or "What am I being graded on?"

### [ARCHITECTURE.md](ARCHITECTURE.md)
**Read:** Before Stage 1, Stage 3+  
**Reference:** When implementing core features  
**Contains:**
- Two-process architecture deep-dive
- IPC communication design
- Elevation model
- Design decisions & trade-offs
- Code organization patterns

**Use case:** "How does this actually work?" or "Why is it designed this way?"

### [docs/IPC_CONTRACT.md](docs/IPC_CONTRACT.md)
**Read:** Stage 1, before Stages 3-7  
**Reference:** When adding new messages  
**Contains:**
- Message schema (JSON format)
- All message types (requests, responses, notifications)
- Versioning strategy
- Example messages
- Error handling protocol

**Use case:** "What message should I send?" or "How do I add a new operation?"

### [DESIGN_GUIDE.md](DESIGN_GUIDE.md)
**Read:** Stage 2, Stage 4, Stage 8  
**Reference:** When building UI components  
**Contains:**
- Design token specifications
- Component patterns & examples
- State variants (empty, loading, error)
- Typography & spacing scales
- Color system

**Use case:** "How should this button look?" or "What's the spacing for this card?"

### [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md)
**Read:** Stage 2 (detailed), Stage 4 (reference)  
**Reference:** Design token deep-dives  
**Contains:**
- Detailed color palette
- Complete typography system
- Spacing scale (8px base)
- Component specifications
- Design tokens CSS/Dart

**Use case:** "What's the exact font size for body text?" or "Show me the color palette."

### [docs/ELEVATION_STRATEGY.md](docs/ELEVATION_STRATEGY.md)
**Read:** Stage 6 & 7  
**Reference:** When implementing UAC flows  
**Contains:**
- UAC elevation design & rationale
- When to elevate (Stage 6, 7 only)
- When NOT to elevate (startup, other operations)
- Elevation flow diagrams
- Error handling for elevation

**Use case:** "When should I ask for elevation?" or "How does UAC work in this app?"

### [docs/SCANNING_STRATEGY.md](docs/SCANNING_STRATEGY.md)
**Read:** Stage 3  
**Reference:** When optimizing scan performance  
**Contains:**
- Unelevated vs. elevated scanning trade-off (30x difference)
- Why we use unelevated (constraint resolution)
- Progressive streaming rationale
- Memory management for 1M+ files
- Performance optimization approaches

**Use case:** "Why is scanning slow?" or "How do I handle large volumes?"

### [docs/TESTING_GUIDE.md](docs/TESTING_GUIDE.md)
**Read:** Stage 9  
**Reference:** When writing tests  
**Contains:**
- Test strategy (unit, integration, performance, UI)
- Test checklists per feature
- DPI scaling test procedure
- Performance benchmark procedure
- Accessibility audit procedure

**Use case:** "How do I test DPI scaling?" or "What tests are required?"

### [docs/API_REFERENCE.md](docs/API_REFERENCE.md)
**Read:** As needed  
**Reference:** When implementing IPC handlers  
**Contains:**
- Engine API documentation
- Method signatures
- Parameter descriptions
- Return value documentation
- Error codes

**Use case:** "What parameters does StartScan take?" or "What does QueryNode return?"

### [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
**Read:** When stuck  
**Reference:** Error resolution  
**Contains:**
- Common issues & solutions
- Known limitations
- Debugging tips
- Performance troubleshooting
- Environment setup issues

**Use case:** "Why isn't IPC connecting?" or "Why is memory usage so high?"

### [PROJECT_STRUCTURE.txt](PROJECT_STRUCTURE.txt)
**Read:** Before Stage 1 (folder setup)  
**Reference:** When organizing files  
**Contains:**
- Complete folder tree
- File descriptions
- Organization principles
- Which files go where

**Use case:** "Where should I put this file?" or "What's the folder structure?"

---

## 🔍 Quick Reference Checklists

### Before You Start
- [ ] Read [README.md](README.md)
- [ ] Read [BUILD_STAGES.md](BUILD_STAGES.md)
- [ ] Create folder structure from [PROJECT_STRUCTURE.txt](PROJECT_STRUCTURE.txt)
- [ ] Read [ARCHITECTURE.md](ARCHITECTURE.md)

### Starting Each Stage
1. Open [GETTING_STARTED.md](GETTING_STARTED.md)
2. Find your stage
3. Read "Read:" documents
4. Follow "Build:" checklist
5. Review "Deliverable:" section

### Before Finishing Each Stage
1. Check [BUILD_STAGES.md](BUILD_STAGES.md) → your stage → "Success Criteria"
2. Check [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md) → your stage → scoring table
3. Verify all "Deliverables Checklist" items
4. Get stage sign-off ✅

### Before Submitting
1. Review [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md) → "Overall Project Scoring"
2. Run all tests from [docs/TESTING_GUIDE.md](docs/TESTING_GUIDE.md)
3. Verify DPI scaling (100%, 125%, 150%)
4. Measure cold start time (<3s target)
5. Check [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md) → "Hard Fails"
6. Prepare submission notes (see below)

### Submission Notes Template
```
## Design Decisions

### Unelevated vs. Elevated Scanning
[Your reasoning for choosing unelevated approach]

### UI Polish & Design References
[Which products you studied: CleanMyMac X, DaisyDisk, Linear]

### IPC Contract Design
[How you structured messages for extensibility]

### Performance Optimizations
[Trade-offs you made for speed/memory]

## Known Limitations
[Any edge cases or unsupported scenarios]

## Test Results
- [ ] DPI scaling verified (100%, 125%, 150%)
- [ ] Cold start time: ___ seconds
- [ ] Scan speed: ___ seconds for 50GB
- [ ] Package enumeration: ___ items
- [ ] All integration tests passing
- [ ] No memory leaks detected

## References
[Design products studied, articles read, etc.]
```

---

## 🎯 Document Dependency Map

```
README.md (START)
    ↓
BUILD_STAGES.md (PLAN)
    ↓
GETTING_STARTED.md (NAVIGATE)
    ├→ ARCHITECTURE.md (Stage 1 technical)
    ├→ DESIGN_GUIDE.md (Stage 2)
    │   └→ DESIGN_SYSTEM.md (detailed)
    ├→ docs/IPC_CONTRACT.md (Stage 1, 3-7)
    ├→ docs/SCANNING_STRATEGY.md (Stage 3)
    ├→ docs/ELEVATION_STRATEGY.md (Stage 6-7)
    ├→ docs/API_REFERENCE.md (reference)
    ├→ docs/TESTING_GUIDE.md (Stage 9)
    ├→ docs/TROUBLESHOOTING.md (when stuck)
    └→ ASSESSMENT_RUBRIC.md (quality gates)
```

---

## 📞 Help & Support

### If you're stuck
1. Check [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
2. Search this index for your topic
3. Review the specific stage guide in [GETTING_STARTED.md](GETTING_STARTED.md)
4. Re-read the relevant document from this index

### If you're unclear about:
- **"What do I build?"** → [BUILD_STAGES.md](BUILD_STAGES.md)
- **"How do I build it?"** → [ARCHITECTURE.md](ARCHITECTURE.md)
- **"What should it look like?"** → [DESIGN_GUIDE.md](DESIGN_GUIDE.md)
- **"Is this good enough?"** → [ASSESSMENT_RUBRIC.md](ASSESSMENT_RUBRIC.md)
- **"How do I test it?"** → [docs/TESTING_GUIDE.md](docs/TESTING_GUIDE.md)
- **"Why isn't it working?"** → [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)

---

## 📊 Document Statistics

| Category | Count | Total Pages |
|----------|-------|-------------|
| Core Planning | 4 | ~40 |
| Technical Design | 2 | ~20 |
| Implementation Guides | 4 | ~30 |
| Reference & Troubleshooting | 2 | ~10 |
| **Total** | **12** | **~100** |

**Recommended Reading Time:** ~4-5 hours total (spread across project)

---

## 🔄 Document Update Timeline

- [README.md](README.md) — Last updated 2025-07-29
- [BUILD_STAGES.md](BUILD_STAGES.md) — Last updated 2025-07-29
- [ARCHITECTURE.md](ARCHITECTURE.md) — Last updated 2025-07-29
- [DESIGN_GUIDE.md](DESIGN_GUIDE.md) — Last updated 2025-07-29
- All docs — Version 1.0, IPC Contract v1.0

**Next Review:** When adding new features beyond Stage 9

---

**Start with [README.md](README.md), then use this index to navigate. Good luck!** 🚀

