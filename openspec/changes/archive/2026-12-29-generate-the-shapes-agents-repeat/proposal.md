## Why

The owner wrote on 2026-11-28 (translated): "Can we help the platform's agents and raise their efficiency? More meta-programming? Make an optimistic 12-hour plan and stick to it." Lanes and coders write the same shapes by hand again and again. In the 14 days to 2026-11-28 on `main` (`d5847eede`) `git log --since=14.days --diff-filter=A` shows 492 new change proposals, 19 new `loop_host` task files with 26 new templates, 48 new `loop_host` test files of which 14 drive `lagrange-lane-gate`, 5 new steward modules with 5 steward test files, and 2 new source rules with 4 source-rule test files. Each hand-written copy repeats the same ids, headers, fixture and failing-test scaffolding that an existing generator already writes for one shape, the scenario skeleton (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.scenario_skeleton.ex:1`), which prints a test and writes no file. See design.md, Evidence.

## What Changes

- **`verification/FR-9102`: five `mix lagrange.gen.SHAPE` generators.** `change`, `source_rule`, `steward_rule`, `loop_host_task` and `gate_entry` write the files of their shape with every id drawn from `mix gatehouse.openspec.id_next`, a test stub that fails until its body is written, and print what is left to write.
- **`verification/FR-9103`: a generator never overwrites** and refuses a bad name before writing anything.
- **`verification/FR-9104`: with `--change NAME`** a generator appends its requirement to that change's delta spec.
- **`verification/FR-9105`: ids are reserved from the repository's counter** and the task prints ids, files and the list of what is left.
- The `lagrange-lane-protocol` skill names the five commands, one line each.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: ADDED `verification/FR-9102`, `verification/FR-9103`, `verification/FR-9104`, `verification/FR-9105`.

## Non-Goals

- Editing `lagrange-lane-gate`, `main.yml`, `.gatehouse.exs` or the steward policy file: a generator writes new files and prints the line to add.
- Quiet tools, the round cap and spend (lane lgagenttools-1128) and steward rules (lane lgautonomy-1128).

## Metric

- New-file count of the five shapes per 14 days, written by hand today: 492 changes, 19 task files, 14 lane-gate tests, 5 steward modules, 2 source rules. Target: each new one starts from a generator; measured by the generator's marker `body not written` never reaching `main`.

## Impact

- `ops/lib/gen.ex` and `ops/lib/gen/*.ex` (`Ops.Gen`; the shapes write Lagrange repository paths, which `verification/FR-058` keeps out of `gatehouse_openspec`): the writer and five shapes.
- `ops/lib/mix/tasks/lagrange.gen.*.ex`: five tasks.
- `ops/test/gen_test.exs`: the tests.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`: five lines.
