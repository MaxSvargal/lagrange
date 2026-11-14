# SCR-001: `--stale` rehearses a different set than the gate asks for, and parallel rehearsals collide

Status: accepted

Recommended: replace `--stale` with `--pending`, the exact set of `Ops.LoopRehearsal.pending/2`, run in one VM, and name the scratch directory uniquely across OS processes.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-351`, design D1 and D3
Iterations affected: one landing (land/1114M, 2026-11-14)
Cost to date on this criterion: not measured

## Current text

> `mix lagrange.loop rehearse` SHALL accept several changes, and `--stale`
> for every open change whose `rehearsal.txt` records another
> `packages/lagrange_loop/lib` tree, and SHALL run one rehearsal turn for
> all of them.

## Why the loop cannot satisfy it

MEASURED 2026-11-14 (orchestrator, land/1114M):

- The prepush `loop.rehearsal` step named 101 changes, the set of
  `Ops.LoopRehearsal.pending/2`: the stale records plus every open change
  the step names that holds no `rehearsal.txt` while the diff touches the
  loop's accounting (`coding-loop/FR-266`). `Ops.LoopRehearsal.stale/1`, the
  set `--stale` is written against, gave 29. The operator rehearsed the 29
  first and the gate still refused 72. A `--stale` built as written leaves
  the same gap: it never reaches a change with no record.
- Running the rehearsals as separate `mix` processes in parallel failed 90
  of 101. `Lagrange.Loop.Rehearsal.run/3` names its scratch
  `System.tmp_dir!()/lagrange-rehearsal-#{System.unique_integer([:positive])}`,
  which is unique inside one VM only, so two processes picked the same
  directory; and parallel `mix` runs in one `_build` raced on protocol
  consolidation. Sequential reruns converged.

FR-351 already wants one turn for many changes, which removes the parallel
runs; it does not name the set the gate asks for, and it leaves the scratch
name unique per VM only, so a second `mix` process (a lane, a land and an
operator at once) still collides.

## Fault layer

Spec

The selector `--stale` and its definition are in the requirement text; an
implementation that met it would still rehearse 29 of 101.

## Proposed replacement

> `mix lagrange.loop rehearse` SHALL accept several changes, and
> `--pending` for exactly the changes the prepush `loop.rehearsal` step
> would name on this checkout (`coding-loop/FR-246`, `coding-loop/FR-266`),
> and SHALL run one rehearsal turn for all of them in one VM. When the turn
> converges it SHALL write the same record (`coding-loop/FR-246`) into the
> `rehearsal.txt` of each named change; when it does not, it SHALL write
> none and SHALL exit non-zero naming each change. The scratch directory of
> a rehearsal SHALL be unique across OS processes, so two rehearsals started
> at once on one host never share it. `mix lagrange.land` SHALL rehearse its
> pending changes through one such run and SHALL commit their records in one
> commit.

Scenarios: S1 and S2 run `rehearse --pending` instead of `--stale`, with a
fixture that holds one stale record and one change with no record whose
branch touches the loop's accounting; S1 then asserts both records are
written. Added:

> #### Scenario: two processes at once {#coding-loop/FR-351/S4}
> - **GIVEN** two OS processes that each call the rehearsal with no `:scratch` option in the same millisecond
> - **WHEN** both create their scratch directory
> - **THEN** the two paths differ and neither run removes the other's directory

Design D1 names `pending/2` (from `ops`, or its logic moved into
`lagrange_loop` so the mix task does not depend on `ops`) in place of
`stale/1`; D3 is unchanged. The scratch name adds the OS pid and a random
suffix (or uses `System.tmp_dir!()` with `File.mkdir/1` retried on
`:eexist`).

## Behavior change?

**YES**

The selector widens from the stale records to the set the gate grades, and
the scratch path changes form. A person decides.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (add `coding-loop/FR-351/S4`)
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `coding-loop/FR-351/S1`, `S2`, `S4`

## Alternatives considered

- Keep `--stale` and add `--pending` beside it. Rejected: two selectors
  where the gate reads one invites the same wrong pick; `stale/1` stays
  available to code.
- Allow parallel `mix` rehearsals with a per-process `_build`. Rejected:
  one turn serves every change (FR-351), so parallelism buys nothing and a
  second `_build` costs a full compile.

## Decision

By: person
Date: 2026-11-14
Rationale: accepted as recommended; `--pending` rehearses the set the gate asks for, sequentially in one VM, with a scratch name unique across OS processes. The orchestrator decided for the owner under standing permission 13 (full autonomy, granted in chat on 2026-11-14).
