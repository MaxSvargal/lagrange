# SCR-001: task 4.1 asks `mix gatehouse.openspec.check` to exit 0, and it exits 1 on the base for a finding outside this change

Status: accepted

Recommended: tick 4.1 on `mix precommit` and `openspec validate --strict` exiting 0 and `mix gatehouse.openspec.check` naming no finding of this change; the red `SpecRefs` row is the base defect SCR-001 of `catch-on-commit-what-the-push-catches` already covers, and it clears when that change is archived.

## Trigger

Signature: contradiction
Criterion: task 4.1
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate provide-a-release-kit-for-ash-oban-products --strict`. Verify each exits 0.

## Why the loop cannot satisfy it

On the lane head `mix gatehouse.openspec.check` fails with one blocking
finding: `Gatehouse.OpenSpec.SpecRefs` reports "`PhoenixTest.Playwright`
names nothing in the tree" at `openspec/specs/verification/spec.md:1038`.
That file is read-only for agents and this change does not touch it: the
diff from the base `d356804d8` changes nothing under `openspec/specs`, and
the same file names the module at the base. The other findings it prints
(`SpecBytes`, `PersonFiles`, `ScrStatus`) only report, and each names a file
of another change or an unchanged spec. `mix precommit` and `openspec
validate provide-a-release-kit-for-ash-oban-products --strict` exit 0.

## Fault layer

Task

## Proposed replacement

> Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate provide-a-release-kit-for-ash-oban-products --strict`. Verify `precommit` and `validate` exit 0 and `openspec.check` names no file of this change.

## Behavior change?

**NO**

No code changes; only the bar of a gate-run task.

## Blast radius

contained
Capabilities affected: none

## Downstream regeneration required

- [ ] tasks.md (task 4.1 only)

## Alternatives considered

- Add a row for `PhoenixTest.Playwright` to `ops/baselines/spec_refs.baseline`
  here. Rejected: SCR-001 of `catch-on-commit-what-the-push-catches` owns that
  decision, and a baseline row is a person's call.
- Tick 4.1 as written. Rejected: its verify line does not hold.

## Decision

By: person (standing permission 13; owner 2026-11-14: "continue fully autonomously, accept all proposals and agree on my behalf")
Date: 2026-11-14
Rationale: the only blocking finding is a base defect owned by SCR-001 of catch-on-commit-what-the-push-catches; this change touches nothing under openspec/specs. 4.1 holds when precommit and validate exit 0 and the check names nothing from this change.
