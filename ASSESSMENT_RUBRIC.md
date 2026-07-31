# Assessment criteria (ranked)

From the Trial Task brief. Earlier items outweigh later ones.

1. **Interface quality** — consumer product, not a system utility. Empty/loading/error states designed.
2. **T4 gate passes** — binary. New Windows profile must not get the removed package.
3. **Architecture §2 as specified** — no privileged work in Flutter, no listening socket, no elevation at startup.
4. **T2 pages rather than serialising the full tree.**
5. **T5 blocks rather than warns.**
6. **T7 failure modes are handled.**
7. **T3 metadata is data-driven.**
8. **T2 elevation conflict identified** — this build uses unelevated recursive walk; see submission notes.

## Quality gates for this repo

- `./scripts/test.sh` green (engine unit, UI unit/widget/golden, IPC e2e, cold start, no orphans).
- `./scripts/lint.sh` green (format + analyze + contract conformance).
- Contract surface from `--print-contract` matches Dart constants.
