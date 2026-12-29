## Why

Thirteen tests of `lagrange_loop` and `gatehouse_openspec` are red on main 4a73be73 on Linux; the loop's seven files are listed at `openspec/changes/judge-the-red-loop-tests-by-their-requirements/tasks.md:3`. A lane that runs them cannot tell its own fault from an old one. Eight scenarios have a test that carries no tag, so the scenario links count them as unproven.

## Evidence

- MEASURED 2026-12-29 on 4a73be73: 8 of 48 red in the named files of `lagrange_loop`, 6 of 194 in those of `gatehouse_openspec`. `SlotWaitItemTest` and `DepsCacheTest` were green.
- Each red test described a behaviour an accepted requirement or a later owner decision replaced. No fault in product code was found.

## What Changes

- The loop's tests follow `coding-loop/FR-293`, `FR-462`, `FR-591`, `FR-1960`, `FR-2047` and `FR-2262` as they read now; `migrate` has no MCP tool, like `setup`.
- The plugin's tests follow `testing/FR-2170` and the warning on a red parent. The text of `testing/FR-2063/S4` still says "refuses": SCR 001 of `gate-a-lane-once-at-hand-back`.
- Two skills no longer name a `docs/agents/` path a product lacks, and the reviewer skill is under its 200 lines.
- `deployment/FR-9183/S4`, `coding-loop/FR-417/S5`, `FR-417/S6`, `FR-611/S5`, `FR-1616/S6`, `FR-1653/S3`, `FR-10012/S3` and `FR-12303/S5` are tagged on the tests that prove them, and the scenario texts their accepted SCRs hold are in the seven change specs, word for word.

## Non-Goals

- Product code, a gate, a ceiling or a baseline.

## Impact

- Tests of `lagrange_loop`, `lagrange_host` and `gatehouse_openspec`; three texts under `packages/gatehouse_openspec/priv/claude_plugin/skills/`.

## Consumers

- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`: every reviewer session of a product reads it.
  - Cost: none; no rule was dropped.
  - Escape hatch: none needed.
