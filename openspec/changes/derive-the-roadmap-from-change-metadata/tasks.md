## 1. Fields

- [ ] 1.1 Add `stream:`, `exclusive:`, `milestone:`, `plan:` and `origin:` to the metadata block of `docs/agents/conventions.md` and to the dialect's key map, and `streams:` and `milestones:` to `Gatehouse.OpenSpec`'s `@defaults`; add the planned and maintenance predicates; verify `verification/FR-1011/S4`; oracle: requiring a contract for every planned draft leaves S4 a draft to plan.

## 2. Roadmap

- [ ] 2.1 Add `mix gatehouse.openspec.roadmap` with waves, states, `--json` and `--markdown`, writing no file; verify `verification/FR-1011/S1`, `S2` and `S3`; oracle: counting an archived dependency as open puts S1's B in wave 1.
- [ ] 2.2 Report cycles, dangling dependencies and unknown streams in the status check; verify `verification/FR-1012/S1`, `S2` and `S3`; oracle: matching archive folder names instead of the archive index reports S3's `B` as dangling.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate derive-the-roadmap-from-change-metadata --strict`.
