# SCR-003: Six older requirements still order the fetch inside the tick

Status: accepted

Recommended: a) each of the sentences below names the preparation of `coding-loop/FR-741` instead.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-319`, `coding-loop/FR-569`, `coding-loop/FR-1940`, `coding-loop/FR-1962`, `coding-loop/FR-2258`, `coding-loop/FR-10244`
Iterations affected: this lane; 7 expectations of `packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs` changed with it
Cost to date on this criterion: that of SCR-001

## Current text

1. FR-319: "SHALL start no loop, no plan run and no staging deploy; it SHALL keep
   one open inbox item for the orchestrator keyed `pin:<branch>` naming both pins
   and the commit; it SHALL then move the checkout, run `mix deps.get`, and exit
   with status 75". "A `deps.get` that fails SHALL [...] keep the item with the
   command's last lines". S1: "the `:start` seam is never called".
2. FR-569: "it SHALL move the checkout, run `mix deps.get`, and exit with status
   75". "A `deps.get` that fails SHALL leave the checkout on the old commit, start
   nothing, keep one open item keyed `pin:<branch>`". S1: "the `:start` seam is
   never called, the checkout is at the new commit when the seam runs". S2: "each
   tick starts nothing", "one `pin:main` item".
3. FR-1940: "run `mix deps.get`, and exit with status 75, starting no loop, no
   plan run and no staging deploy. A `deps.get` that fails SHALL hold the tick
   with the item". S1 and S2 likewise.
4. FR-1962: "Before each tick the watch SHALL run `mix compile` in its checkout,
   once per tree of `HEAD`; when the build fails it [...] SHALL hold its ticks
   without exiting until the tree moves."
5. FR-2258: "SHALL run `mix deps.get` only once the checkout's HEAD is at that
   commit". S1: "with pin B the seam ran at the new commit". S3: "the seam ran".
6. FR-10244: "A failed step SHALL leave the drop-in as it was and hold the tick
   with the `pin:` item."

## Why the loop cannot satisfy it

Each sentence stops the starts for the length of a fetch or a build, or as long as
one fails. That is the standstill SCR-001 removes, so both cannot hold.

## Fault layer

Spec

## Proposed replacement

a) 1. FR-319: "it SHALL prepare that commit (`coding-loop/FR-741`) and go on
      ticking and starting on the commit it is on; once it is prepared it SHALL
      move the checkout, open the `pin:<branch>` item with both pins and exit with
      status 75. A preparation that fails SHALL leave the checkout on the old
      commit with the `deps:<checkout>` item, and no exit." The rule that the new
      commit's `.gatehouse.exs` is read only by its own code stays.
   2. FR-569: the same without the `pin:` item; its S1 and S2 name the starts that
      go on and the `deps:` item.
   3. FR-1940: "it SHALL prepare the checkout's commit, go on starting work, and
      exit with status 75 once it is prepared; a failure keeps the `deps:` item
      and holds nothing."
   4. FR-1962: "A checkout with no build stamp SHALL be compiled before the first
      tick, under the holds below; a stamped one that moved SHALL be compiled
      beside the ticks (`coding-loop/FR-742`)." The holds stay for the first build.
   5. FR-2258: "SHALL run `mix deps.get` only in a tree at that commit". S3: "the
      seam does not run again".
   6. FR-10244: "A failed step SHALL leave the drop-in as it was, keep the
      `deps:` item and hold nothing."
b) Leave the texts, and the standstill with them.

## Behavior change?

**YES**

As SCR-001 and SCR-002.

## Blast radius

contained
Capabilities affected: loop-watch, coding-loop

## Downstream regeneration required

- [ ] openspec/specs/loop-watch/spec.md, through a MODIFIED delta of this change for FR-319 and FR-569
- [ ] the specs of `restart-the-watch-whoever-moves-its-checkout`, `keep-every-startable-change-running-and-alert-every-silent-stop`, `put-the-watch-checkout-back-on-its-base` and `run-the-code-the-pin-names`

## Alternatives considered

Keeping the `pin:` item for a failed preparation would give one failure two keys:
`coding-loop/FR-741` names the `deps:` one.

## Decision

By: orchestrator, under the owner's standing grant 12 of 2026-11-13 (contained Lagrange SCRs)
Date: 2026-12-24
Rationale: Option a. The older rules named the standstill that FR-741 removes; their guards against a restart loop and against foreign settings stay.
