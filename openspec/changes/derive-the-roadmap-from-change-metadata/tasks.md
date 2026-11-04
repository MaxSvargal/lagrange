## 1. Fields

- [x] 1.1 Add `stream:`, `exclusive:`, `milestone:`, `plan:` and `origin:` to the metadata block of `docs/agents/conventions.md`, and `streams:` and `milestones:` to `Gatehouse.OpenSpec`'s `@defaults`; add the planned and maintenance predicates; verify `verification/FR-1011/S4`; oracle: requiring a contract for every planned draft leaves S4 a draft to plan.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex -- required a contract in the `skip_specs:` branch of `planned?/3`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/roadmap_test.exs -- "with skip_specs, origin agent, a proposal and tasks it is planned and maintenance"

## 2. Roadmap

- [x] 2.1 Add `mix gatehouse.openspec.roadmap` with waves, states, `--json` and `--markdown`, writing no file; verify `verification/FR-1011/S1`, `S2` and `S3`; oracle: counting an archived dependency as open puts S1's B in wave 1.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex -- resolved an archived dependency to an open one in `resolve/3`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/roadmap_test.exs -- "B is in wave 0 and startable, C in wave 1 a draft, A archived, and no file changed"
- [x] 2.2 Report cycles, dangling dependencies and unknown streams in the status check; verify `verification/FR-1012/S1`, `S2` and `S3`; oracle: matching archive folder names instead of the archive index reports S3's `B` as dangling.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex -- read archived names from the archive folder names instead of `ArchiveIndex.changes/1` in `graph_findings/2`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/roadmap_test.exs -- "a dependency archived under a dated folder and in the index reports nothing"

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate derive-the-roadmap-from-change-metadata --strict`.
