# SCR-002: the first sidecar write is a person's commit, and S3 has no package grader

Recommended: accept: the person applies `patches/ash-sync-first-write.patch`, and `verification/FR-1069/S3` is graded by the Lagrange gate step `ash sync`; behaviour NO.
Covers: openspec/changes/move-the-openspec-process-tasks-into-gatehouse-openspec/tasks.md#2.2

Status: decided
Decision: accepted as proposed (orchestrator under standing permission 1, 2026-11-06); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: task 2.2 and the contract row `verification/FR-1069/S3 -> test/gatehouse/open_spec/ash_sync_test.exs`

## Current text

> Run `gatehouse.openspec.ash_sync` in Lagrange with `--write`, hand the diff under `openspec/specs/` to a person to commit, then add `--check` to Lagrange's `list(:openspec_check)`; verify `verification/FR-1069/S3`.

## Why the loop cannot satisfy it

`openspec/specs/**` is read-only to agents. The run rewrites five sidecars (accounts, assets, metering, model-access, tenancy): the generated line now names `mix gatehouse.openspec.ash_sync`, and four domains carry DSL drift the old sidecars missed. The diff is saved as `patches/ash-sync-first-write.patch` in this change. Until it is applied, `--check` fails in Lagrange, so the gate step `ash sync` reports and does not block.

`verification/FR-1069/S3` runs the task in the Lagrange workspace, where Lagrange's own domains load. `packages/gatehouse_openspec` cannot load those apps from its own test run, so the contract's test file cannot grade it.

## Fault layer

Contract

## Proposed replacement

The person applies the patch (`git apply openspec/changes/move-the-openspec-process-tasks-into-gatehouse-openspec/patches/ash-sync-first-write.patch`) and commits it. The `ash sync` step in `ops/lib/gates.ex` then drops its rescue, and the contract row for `verification/FR-1069/S3` names `ops/test/gates_test.exs` (app `ops`) or is graded by `mix gatehouse.openspec.ash_sync --check` in `mix precommit`.

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: verification

## Alternatives considered

- A package test that shells out to the workspace root. Rejected: a package test that depends on the enclosing repository breaks when the package is used alone.

## Decision

Decided 2026-11-06: accepted as proposed (orchestrator under the owner's
standing permission 1, behaviour-neutral). The patch is committed as
88727589a with `Approved-By: person`. The `ash sync` step in
`ops/lib/gates.ex` no longer rescues and blocks `mix openspec.check`; it
is the grader of `verification/FR-1069/S3`, which its `checks:` text
names. The contract row is unchanged: the package test still grades S1
and S2, and S3 is graded by the gate step.
