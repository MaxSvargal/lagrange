## 1. Fields

- [ ] 1.1 Add `stream:`, `exclusive:` and `milestone:` to the metadata schema and the dialect, and optional `streams:` and `milestones:` lists to `.gatehouse.exs`; verify with `mix gatehouse.openspec.status` over a fixture holding both fields.

## 2. Roadmap

- [ ] 2.1 Add `mix gatehouse.openspec.roadmap` with waves, states, `--json` and `--markdown`, writing no file; verify `verification/FR-1011/S1`, `S2` and `S3`; oracle: counting an archived dependency as open puts S1's B in wave 1.
- [ ] 2.2 Report cycles, dangling dependencies and unknown streams in the status check; verify `verification/FR-1012/S1` and `S2`; oracle: resolving dependencies against open changes only reports S1's archived A as dangling in `verification/FR-1011/S1`.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate derive-the-roadmap-from-change-metadata --strict`.
