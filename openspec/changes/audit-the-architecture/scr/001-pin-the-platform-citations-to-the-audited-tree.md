# SCR-001: pin the `platform.ex` citations to the tree the audit read

Status: accepted

Recommended: accept; the citations resolve again and say what the audit saw, with no change to any verdict or task.

<!-- Written by the integration's openspec.check fix on 2026-12-03. -->

## Trigger

Signature: stale link
Criterion: the `citations` step of `mix openspec.check`: four citations
name a bare `platform.ex`, and two files end in it
(`packages/lagrange_kernel/lib/lagrange/platform.ex`,
`packages/lagrange_host/lib/lagrange_host/platform.ex`)
Iterations affected: none; no task of this change is ticked
Cost to date on this criterion: $0.00

## Current text

proposal.md, Why:

> a password-reset mail that waits two hours after a node is lost
> (`packages/lagrange_kernel/lib/lagrange/platform.ex:87`), one crashing
> extension that can stop the whole platform (`platform.ex:39`), and no way

design.md, the S2 row: `(`packages/lagrange_kernel/lib/lagrange/platform.ex:37`)`;
the S3 row: `` `Lifeline rescue_after: :timer.hours(2)` (`platform.ex:87`) ``.

design.md, Oban: `Pruner 3 days, Lifeline 2 hours, Cron (`platform.ex:81-91`).`

design.md, finding 3: `on `Lifeline rescue_after: :timer.hours(2)` (`platform.ex:87`);`

## Why the loop cannot satisfy it

The audit read `packages/lagrange_kernel/lib/lagrange/platform.ex` at
206a8e8fa9, where line 37 is `Supervisor.init(..., strategy: :one_for_one)`,
lines 81 to 91 the Oban plugins and line 87 `Lifeline rescue_after:
:timer.hours(2)`. Line 39 there is blank; the supervisor line it means is
37. The file has since moved: 7f7b1235c4 (`rescue-a-lost-job-in-minutes`)
set Lifeline to ten minutes at line 117, and line 37 is now a `@doc`. A
longer local path would resolve but point at other lines, and would make
the two-hour finding false of the cited line.

## Fault layer

Design

## Proposed replacement

Each of the six citations above becomes a remote citation of the audited
tree, which states what the audit saw:

- proposal.md: `lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:87`
  and, for `platform.ex:39`,
  `lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:37`.
- design.md S2 row: `lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:37`.
- design.md S3 row and finding 3: `lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:87`.
- design.md Oban: `lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:81` to `:91`.

## Behavior change?

**NO**

Only citation text changes. Task 2.1 still verifies each verdict against
the deployed values, and S3's verdict now meets the ten-minute rescue
there.

## Blast radius

contained
Capabilities affected: none

## Downstream regeneration required

- [x] proposal.md: the two citations in the Why
- [x] design.md: the S2 and S3 rows, the Oban line and finding 3

## Alternatives considered

- Cite the current lines (`:55`, `:116` to `:118`). Rejected: the cited
  line would say ten minutes beside text that says two hours.

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-03
Rationale: the six citations name the tree the audit read; no verdict or task changes.
