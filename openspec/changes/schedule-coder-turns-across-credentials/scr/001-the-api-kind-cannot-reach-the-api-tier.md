# SCR-001: The `api` kind cannot run over the `:api` tier from the package that holds the kinds

Status: proposed

Recommended: (c) the `api` kind uses its own HTTP client inside `lagrange_loop`; task 2.4 and the design's reuse record drop "over the `:api` tier".

## Trigger

Signature: contradiction
Criterion: task 2.4; design D2 (the `api` column) and the reuse record line "The `:api` tier of `lagrange_model_access` and its tool loop for the `api` kind"
Iterations affected: task 2.1 (moved its test for the same reason), task 2.4
Cost to date on this criterion: not measured

## Current text

> 2.4 [...] Then add the `api` kind over the `:api` tier, its worktree
> tools, and its passing of each tool call through the product's
> `PreToolUse` hook commands, by design D2. Verify the scenarios and
> `backend_test.exs`.

> The `:api` tier of `lagrange_model_access` and its tool loop for the `api` kind.

## Why the loop cannot satisfy it

The kinds live in `lagrange_loop`: the behaviour `Lagrange.Loop.Agent`,
its contract check `Lagrange.Loop.Agent.Kind` and the `claude_cli` kind
`Lagrange.Loop.Agent.Cli` (task 2.1 recorded this and moved its test into
`packages/lagrange_loop/test/lagrange/loop/harness_kinds_test.exs`).
`lagrange_loop` does not depend on `lagrange_model_access`, and
`lagrange_model_access` does not depend on `lagrange_loop`. An `api` kind
"over the `:api` tier" needs one package to call the other:

- a `lagrange_loop` dependency on `lagrange_model_access` pulls the model
  access domain, its Ash resources, credentials store and media backends
  into the loop's release and into every product that runs the loop, and
  the package boundary gate (`boundary.packages`) and the package surface
  snapshots change for a single kind;
- an `api` kind inside `lagrange_model_access` cannot implement
  `Lagrange.Loop.Agent` or be checked by `Lagrange.Loop.Agent.Kind`, which
  are in `lagrange_loop`, so `coding-loop/FR-184/S3` cannot refuse it.

Either way the task as written changes package dependencies the change does
not name, which is a choice for a person.

## Fault layer

Plan

The design's reuse record assumes the kinds and the `:api` tier share a
package; they do not, and the spec texts (`model-access/FR-075`,
`FR-076/S3`) do not require the tier, only its behaviour.

## Proposed replacement

> 2.4 Write `model-access/FR-076/S3` and the `api` rows of
> `model-access/FR-075` first in
> `packages/lagrange_loop/test/lagrange/loop/harness_kinds_test.exs` with a
> stubbed HTTP endpoint; red with no `api` kind. Then add the `api` kind in
> `lagrange_loop` with its own HTTP client to the Messages API (the
> runtime's `:httpc` or the loop's existing HTTP dependency), its worktree
> tools, and its passing of each tool call through the product's
> `PreToolUse` hook commands, by design D2. Verify the scenarios and the
> existing `Agent.Cli` tests.

Reuse record: drop the `:api` tier line; add "the refusal classes
`:quota` and `:rate_limit` with `retry_after_ms` are mirrored, not
imported, from `Lagrange.ModelAccess.Backend.Refusal`".

## Behavior change?

**NO**

`model-access/FR-075` and `FR-076/S3` state what an `api` turn does (one
turn, only the loop's tools, the product's hooks, 429 as `:rate_limit`
with `retry-after`, a spend limit as `:quota`), not which module sends the
request. A turn under the replacement makes the same calls and returns the
same refusals. What differs is that the `api` kind does not share the
`:api` tier's retries, metering and credential store: its key comes from
`key_env` alone, as `coding-loop/FR-184` already states.

## Blast radius

contained
Capabilities affected: model-access (the `api` kind only)

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/<capability>/spec.md
- [x] tasks.md (task 2.4 text)
- [x] design.md (reuse record)
- [ ] tests for `model-access/FR-075`, `model-access/FR-076/S3` (written by 2.4 as replaced)

## Alternatives considered

a) `lagrange_loop` depends on `lagrange_model_access` and the kind calls the
   `:api` tier. Rejected as the recommendation: it adds a heavy dependency to
   every loop release for one kind, and moves the boundary the package gate
   guards.
b) Move `Lagrange.Loop.Agent` and `Agent.Kind` into a small shared package
   both depend on. Rejected for now: it moves the behaviour every kind and
   runner call implements, a larger change than one kind needs; it stays open
   if a second package grows kinds.
c) The recommendation above.

## Decision

By:
Date:
Rationale:
