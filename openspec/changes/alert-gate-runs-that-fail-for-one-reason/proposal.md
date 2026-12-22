## Why

Owner 2026-12-22, approving the proposal "Lagrange reports when three checks in a row fail identically" (translated): "Yes, take it into work."

On 2026-12-22, 38 of 69 loop precommits of RESHER on 178 failed with the same first error (`can't find include file "yamerl_nodes.hrl"`) and 20 with `lock mismatch`, and nobody was told for a day. 19 of the last 36 hours' reds were recorded as class `lint` with every step of the gate as the cause and went to a coder: `Lagrange.Loop.Verdict` (`packages/lagrange_loop/lib/lagrange/loop/verdict.ex:30`) knew only the lower-case `could not compile dependency`, and Mix prints `Could not compile dependency` when rebar fails.

The invariant: when the environment breaks for everyone, one alert names the cause within three failed runs, and no coder turn is spent on it.

## What Changes

- **A build that broke in a dependency is `harness`.** Both spellings of the message match, so the red is `cold-build` under the rules of `coding-loop/FR-1925`, whose text stays as it is.
- **Each red records its first error, its signature and whether it lies outside the change's files (`coding-loop/FR-12242`)**, by `Gatehouse.Events.signature/1`. A broken dependency is keyed by the dependency, because a parallel compiler names its files in no fixed order.
- **The health pass raises one alert per repository when three finished reds in a row share a signature (`coding-loop/FR-12242`)**, and closes it on the next green run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-12242` (added).

## Non-Goals

- Repairing the cause: the alert names it, the orchestrator or the steward acts.
- Holding new gate runs while the alert is open.
- Classing runs recorded before this change: they hold no signature and never count.

## Metric

- Gate runs of one repository that failed for one reason before anyone was told: 38 on 2026-12-22. Target 3.
- Probe: `mix lagrange.loop inbox` on the loop host lists one open `alert:gate:repeat:REPO` item while the last 3 finished reds of REPO share a signature, and none after its next green run.

## Impact

- `packages/lagrange_loop`: `verdict.ex`, `gate_class.ex`, `runner.ex` (`trace/5`), `health_pass.ex` (limit `same_reds`), new `health_pass/repeated_red.ex`.
