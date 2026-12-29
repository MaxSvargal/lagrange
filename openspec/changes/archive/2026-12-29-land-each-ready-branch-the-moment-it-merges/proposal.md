## Why

The owner, 2026-12-11 (translated): "merge what is ready even faster". The landing is `ops/lib/ship.ex:1` and the drivers `packages/gatehouse/lib/gatehouse/merge_drivers.ex:118`.

## Evidence

Measured 2026-12-11 on RESHER:

- `main` stood still from 13:55Z to 17:38Z while 20 lanes ran.
- Of 7 finished lane branches merged onto `main` by hand at 17:45Z, 1 merged clean and 6 conflicted on:
  `priv/gettext/ru/LC_MESSAGES/{ui,fields}.po` (5 of 6), the generated Ash sections of
  `openspec/specs/*/contract.md` (3), `openspec/changes/*/tasks.md` (1), `config/config.exs` and
  `config/test.exs` (2), `test/support/fixtures/registry.ex` (2).
- Trains (merge N branches, one precommit on a seat) took 2 to 4 h each.
- RESHER had never registered the `coding-loop/FR-358` drivers (fixed in RESHER the same day:
  `.gitattributes` `tasks.md merge=tasks`, `mix setup` runs `gatehouse.merge_driver`).

Owner decisions this change follows: 2026-11-27, land on affected tests and run the whole proof after, fix forward
(`eject-a-landings-culprit-by-its-failing-tests`); 2026-12-10, a prepush never holds a landing.

The owner, 2026-12-12 (translated): "You must not wait for checks! Land everything ready at once! Heavy checks are
FULLY asynchronous! And this must be a PLATFORM RULE, not something the orchestrator remembers until its context is
compacted! How do we prevent such delivery situations at all? Automate it. How do we prevent re-fixing again and
again what was already fixed, when the orchestrator just forgot?"

Incident 2026-12-12: 14 loop-fix lanes finished on 2026-12-11 sat about 24 h in train `lgtrain5` and landing train
`lgland6` while they were built and checked; the loop host ran a pin 14 commits behind `main`, and the orchestrator
briefed new lanes for problems those unlanded branches had already fixed.

The rule this change makes a platform rule: a lane hand-back that merges and compiles lands on `main` at once.
`mix precommit`, `mix prepush` and the full suite run after the landing on the heavy-run queue (the async tier) and
only produce fix-forward work or the eject of the culprit by its failing tests (`coding-loop/FR-1586`,
`eject-a-landings-culprit-by-its-failing-tests`). No train or landing waits on a heavy check. The orchestrator's
landing command is `mix lagrange.ship`; the skills say so (`lagrange-orchestrator`, `lagrange-lane-protocol`).

What the specs say today:

- `coding-loop/FR-358` (open draft `land-a-batch-in-one-command`, built in `Gatehouse.MergeDrivers`) declares
  drivers for ledgers, `tasks.md` and generated files with a built-in writer. It is silent on gettext catalogs,
  and `regenerate/2` takes its writers from a fixed map, so a product's generated file has none.
- `mix setup` registers the drivers. The loop's run worktrees and slots (`Lagrange.Loop.Worktree`, prepared by
  `deps.get`, `compile`, `gatehouse.githooks`), the loop checkout (`mix lagrange.loop setup`) and the lane-gate
  seat clones (`tasks/lane_gate.yml`, `git clone --no-checkout`) never run it.
- `coding-loop/FR-256` (`mix lagrange.ship`) runs the landing of `coding-loop/FR-249`: every branch merged into one
  tree, one whole `mix prepush`, then one push. One red or one slow proof holds every branch.
- `verification/FR-064` keeps a project's settings in `.gatehouse.exs`, read only through `Gatehouse.Config`.
  No requirement lists the `.gatehouse.exs` extension points one by one.

## What Changes

- **A gettext catalog merges by entry (`coding-loop/FR-2690`).** A `po` driver keys each entry by `msgctxt` and
  `msgid`: an entry one side added, changed or removed takes that side; one both sides changed alike is kept once;
  one both sides changed differently stays marked. The output is sorted by `msgid`, the header first. `config/1`
  registers it and `mix gatehouse.install` writes `priv/gettext/**/*.po merge=po`.
- **A product names the writer of its generated files (`coding-loop/FR-2691`).** `merge_writers:` in
  `.gatehouse.exs` lists `{glob, mix task args}`. A `merge=regenerate` file with no built-in writer is rewritten by
  the first task whose glob matches it, each task run once on the merged tree, and the output is committed in the
  merge. RESHER: `merge_writers: [{"openspec/specs/*/contract.md", ["openspec.ash.sync"]}]`.
- **Every checkout the loop and the lane gate make merges with the drivers (`coding-loop/FR-2692`).** Each worktree
  or slot `Lagrange.Loop.Worktree` places registers them in its repository, and the loop host role copies the
  first lane-gate clone's `merge.*` keys, after its `mix gatehouse.merge_driver`, to every other seat clone.
- **Ship lands each ready branch the moment it merges (`coding-loop/FR-256`, modified).** `mix lagrange.ship`
  takes the branches in order; each is merged alone onto the current `origin/main` in a throwaway tree, its
  generated files rewritten, compiled, and pushed to `main` at once: compile is the only check before a landing. A
  branch still conflicted after the drivers is listed for one agent; one that does not compile is named; the rest go
  on. Once a branch landed, the whole prepush of the last head (precommit steps, affected and full suite) is queued on
  the heavy-run queue and not waited on; its red is fixed forward or ejects the culprit (`coding-loop/FR-1586`).

Not in this change: `config/*.exs` and `test/support/fixtures/registry.ex` conflicts (no deterministic driver; they
go to the one agent), the RESHER `.gitattributes` line itself, and moving `green` after the queued full run.

## Capabilities

- `coding-loop`: `coding-loop/FR-2690`, `coding-loop/FR-2691`, `coding-loop/FR-2692` (added), beside
  `coding-loop/FR-358`.
- `landing`: `coding-loop/FR-256` (modified).

## Impact

- `packages/gatehouse`: `Gatehouse.MergeDrivers`, `Gatehouse.MergeDrivers.Po`, `priv/po_merge.exs`,
  `Gatehouse.Config` (`merge_writers:`), `Gatehouse.Githooks`, `mix gatehouse.install`.
- `packages/lagrange_loop`: `Lagrange.Loop.Worktree`.
- `packages/lagrange_host`: `roles/loop_host/tasks/lane_gate.yml`.
- `ops`: `Ops.Ship`, `Ops.Land.Queue`, `mix lagrange.ship`; root `mix.exs` setup.
