# SCR-002: task 1.2's "no pair" target counts pairs the module closure cannot hold

Status: accepted

Recommended: accept; `mix gatehouse.reach --compare` prints, as pairs, only those the node graph adds over the files the module graph scans, and counts the others apart with each file they pass through. Task 1.2 is then met on this tree (0 pairs).

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: task 1.2 ("`mix gatehouse.reach --compare` on this tree prints no pair") and design.md Decision 5, against `testing/FR-1296` (a file the code evaluates is followed as code) and `testing/FR-1296/S10`
Iterations affected: 2 (task 1.2, 2026-11-16)
Cost to date on this criterion: $0.00

## Current text

tasks.md, task 1.2:

> Done when `reach_test.exs` grades a two-file fixture and S12 green and
> `mix gatehouse.reach --compare` on this tree prints no pair (the
> prototype printed 7, all from duplicate modules).

## Why the loop cannot satisfy it

After SCR-001 and with the app's `mix.exs` a leaf (Decision 5), the node
closures hold 16463 test-and-file pairs the module closures do not. Every
one of them passes through a file the module graph never scans and keeps
as a leaf: a file that evaluating code names and that defines a module or
makes a call. `testing/FR-1296` and S10 require following such a file as
code, so its pairs are the node closure being sounder than the module
closure, not wider by mistake. Cutting the edges out of those files
leaves 0 pairs. The files, with the tests crossing each:

- `ops/tiers.exs` and `packages/lagrange_test_kit/lib/lagrange_test_kit/tiers.exs`
  (1037 tests): every helper loads the tiers, whose availability checks
  call `LagrangeHost.Config` and name `ops/baselines/gateway_wire.tsv`;
- each package's `mix.exs`, the root `mix.exs`,
  `packages/gatehouse/priv/mix/gate_slot.exs` and `step_alias.exs`
  (118 to 121 tests): code that evaluates the mix projects;
- `packages/lagrange_hosting/test/shares.exs` (131), `config/config.exs`
  (91), `ops/mix.exs` (14) and five test support files (1 to 8).

One test, `packages/lagrange_web_kit/test/lagrange_web_kit/dev_tasks_compiled_out_test.exs`,
calls `LagrangeWebKit.MixProject.project/0` itself; the module graph does
not scan the `mix.exs` that defines it.

## Fault layer

Spec

The target assumed the node closure is a refinement of the module
closure. It is one only over the files both graphs scan.

## Proposed replacement

tasks.md, task 1.2:

> Done when `reach_test.exs` grades a two-file fixture and S12 green and
> `mix gatehouse.reach --compare` on this tree prints no pair over the
> files the module graph scans (the prototype printed 7, all from
> duplicate modules), and names each file outside them that the other
> pairs pass through, with their count.

No requirement or scenario changes.

## Behavior change?

**NO**

`mix gatehouse.reach --compare` is a cross-check for this change. The
closures, keys and selections are the same either way.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] tasks.md (task 1.2's Done line; the tick is the lane's)
- [x] `packages/gatehouse/lib/gatehouse/tests/reach_report.ex` and `mix gatehouse.reach` (the split is written)
- [x] tests (`reach_test.exs`, "the comparison counts apart the pairs through a file evaluated as code")

## Alternatives considered

- Follow an evaluated file as a leaf, as the module closure does:
  rejected, it contradicts S10 and drops the tier checks every helper
  runs.
- Scan the evaluated files in the module closure too: rejected, it widens
  today's closure, which the change leaves alone as the way back.

## Decision

By: orchestrator, under the owner's standing permission 13
Date: 2026-11-16
Rationale: the closures, keys and selections are the same either way; the pairs outside the scanned files are correct under the spec's rule, and each is named with its count.
