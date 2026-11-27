## Why

The report of lane rs12f-1126 (2026-11-27) says the plugin's scoped-tests hook ran `mix test` on 130 after test-file edits of the lane and its subagents, against the owner's rule of 2026-11-26 that tests run on the check host 178 (platform ask A5 of lane asks-1127). The same finding is F4 of `~/lanes/gatecost-1126.md`: the hook ran for `tree_verdict_test.exs` (one Edit) and `pass_share_test.exs` (one Write), and the author then edited tests through Bash only to avoid it.

`packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh:40` runs `mix test "$file"` on every edit of a `*_test.exs` with no look at the host's load or role. `openspec/changes/run-every-agent-guard-from-one-hook-entry/specs/verification/spec.md:99` (`verification/FR-1332`, approved) moves that script into a dispatcher handler and keeps its behaviour.

## What Changes

- **The handler honours the host's load rule (`verification/FR-1577`).** On a host marked as an agent host, or over the load ceiling, the scoped-tests handler SHALL run no `mix test`; it SHALL send the file to the check host as `lagrange-lane-gate` does, or skip with one line naming why.
- **The decision is one function.** A `Gatehouse.Hook` rule reads the host's load and role from the settings of `gates/FR-039` (`openspec/changes/declare-gatehouse-settings-in-one-schema`), so the lane recipe and the handler agree.

## Non-Goals

- What the check host runs for the test file: the existing gate entry.
- Format on edit: unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1577` (added); it extends `verification/FR-1332`.

## Metric

- `mix test` runs started by the hook on 130 in a lane: 2 in gatecost-1126 and 1 or more in rs12f-1126. Target 0.

## Impact

- `gatehouse_openspec`: the scoped-tests handler and the settings schema row (`packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh` until FR-1332 retires the script).
