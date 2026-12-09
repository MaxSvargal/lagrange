## Why

Axonn's approved change `run-the-main-prepush-on-the-loop-seats` moves the
prepush of a push to `main` from the workstation onto the loop host's
lane-gate seats (`## Evidence`). On 2026-12-09 the workstation prepush of Axonn's
`a1c29c634f` ran for more than two hours, 7900 s of it in the affected-test
lanes, while four seats sat built for that load. Three gatehouse parts are
missing for that route, and they are generic, so they belong here
(Principle XIII):

- A seat's prepush verdict lives in that checkout's `_build/prepush.passed`
  and nowhere a pushing clone can read it
  (`packages/gatehouse/lib/gatehouse/gates.ex:1137`).
- `Gatehouse.Tests.Store` is per checkout or per seat group
  (`packages/gatehouse/lib/gatehouse/tests/store.ex:1`); a workstation
  reruns from cold a file a seat already passed under the same closure key.
- A test file that fails on trees whose diffs never reach it fails its lane
  every time, and nothing remembers that the earlier red was unrelated too.

## Evidence

- `packages/gatehouse/lib/gatehouse/gates.ex` on bbf267b70a: `close/6` writes the prepush pass to `_build/prepush.passed` only.
- `packages/gatehouse/lib/gatehouse/tests/store.ex` on bbf267b70a: the pass store reads one local directory.
- Axonn `openspec/changes/run-the-main-prepush-on-the-loop-seats/proposal.md`: the 2026-12-09 prepush of `a1c29c634f`, 7900 s in the affected-test lanes.

## What Changes

- `mix gatehouse.run prepush --publish REMOTE` pushes the run's verdict on
  its tree (tree, commit, seat, gatehouse version, each step's result) to
  REMOTE as `refs/verdicts/prepush/<tree>`; `Gatehouse.Verdict.lookup/2`
  fetches and reads it, keyed by tree (`testing/FR-2078`).
- `Gatehouse.Tests.Store.merge_shared/2` copies the passes of a read-only
  shared store (`GATEHOUSE_SHARED_PASSES`, a path or `HOST:PATH`) into the
  local store before a selection; an unreachable one is said in one line and
  the run goes on locally (`testing/FR-2079`).
- A red test file records its tree and whether the diff from the base
  reached its closure; the second unreached red on another tree quarantines
  the file, its lane's verdict comes from its other files, and
  `mix gatehouse.quarantine` lists it (`testing/FR-2080`).

Skipped: the Axonn hook, seat configuration and mirror receive rule (Axonn
tasks 2.x); writing back to the shared store from a workstation.

## Impact

`packages/gatehouse`: `Gatehouse.Verdict` (new), `Gatehouse.Gates`,
`mix gatehouse.run`, `Gatehouse.Tests.Store`, `Gatehouse.Tests.Affected`,
`Gatehouse.Tests.UnrelatedReds` (new), `Gatehouse.Tests.Lanes`,
`mix gatehouse.quarantine`, two knobs in `Gatehouse.Config`.
