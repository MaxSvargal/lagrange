# SCR-002: a preflight requires only the inputs of the steps that run

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; let `testing/FR-1236` check a `package-lock.json` and its browser only when a step of the run lists its directory in `npm`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: spec demands an input no step of the run reads
Criterion: `testing/FR-1236`
Iterations affected: 1 (the server prepush of land/1114L)
Cost to date on this criterion: $0.00

## Current text

Before its first step, a `prepush` run SHALL check that the hash of each
`package-lock.json` equals the hash `npm ci` recorded in its `node_modules`,
and that the browser revision the installed Playwright package needs is
present.

## Why the loop cannot satisfy it

Task 5.3 added a check beside the lock check: a tracked `package.json` that
depends on Playwright with no tracked lock needs its `node_modules`. It
required every such file, and the server prepush of land/1114L stopped at
75 on `packages/lagrange_browser/priv/template-recorder/node_modules/playwright`,
which no prepush step reads (`PREPUSH_ASSETS` was empty and the base prepush
was green without it).

That check is not in the requirement text, so it now follows the step list:
`Gatehouse.Step` gained `npm`, the package directories whose `node_modules`
the step runs, and the gate passes its steps to the preflight. An unlocked
`package.json` is required only when a step of the run lists its directory.

The lock and browser checks are in the text ("each `package-lock.json`"), so
they still cover every tracked lock. A product whose tracked lock serves no
step of a run (a lock kept for a tool run by hand) hits the same refusal.

## Fault layer

Spec

The requirement names the inputs by what the checkout tracks, not by what
the run's steps read.

## Options

1. Accept: "each `package-lock.json` whose directory a step of the run lists
   in `npm`", and the same for the browser check; a caller that passes no
   steps checks every one, as now. A product declares `npm: ["assets"]` on
   the steps that run its assets (the asset build, the browser tier).
2. Keep the text: every tracked lock stays required. Rejected as the default:
   it refuses a run for an input none of its steps read, which costs a full
   server cycle per occurrence.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept option 1; Gatehouse.Preflight on main still checks every tracked lock and its browser whatever the steps read (npm/2 calls lock_gap/2 on every lock_dirs/1 entry), so FR-1236 names the steps' npm directories, keeps every lock for a caller with no steps, gains S5 and its contract row, design D2 says so, and task 5.6 carries the code.
