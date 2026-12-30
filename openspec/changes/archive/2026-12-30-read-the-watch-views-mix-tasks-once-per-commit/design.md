## Context

See proposal.md, Why. The cost path at `0d7a4bad5`:

`Lagrange.Loop.Watch.ticked/3` -> `Lagrange.Loop.Inbox.withdraw(root, view)`
-> for each waiting run `Lagrange.Loop.Tasks.pick(view, run.change)` ->
`Gatehouse.OpenSpec.Ready.tasks/3` -> `defined(view)`: two `git grep
--untracked -h -o -E` over the tree, plus a listing of `deps/*/lib/mix/tasks`.

`Watch.view/3` checks the base commit out into `<worktrees>/watch` with
`checkout -q --detach --force` and runs `clean -q -fdx` on every tick, so the
view's files, untracked ones included, are a function of the commit. `clean
-fdx` also removes `deps/`, so the dependency listing adds nothing in the
view.

## Decisions

- **D1. The reading is keyed by view path and commit.** `Ready.tasks/4`
  takes `defined:` (a `MapSet` or `:unknown`) and reads the tree only when
  the option is absent. `Tasks.pick/3` passes it through. `Inbox.withdraw/3`
  takes the set from the watch. The watch keeps one entry, `{view_path,
  commit, set}`, in `:persistent_term` under `{Lagrange.Loop.Watch, :defined}`,
  and replaces it when the commit differs. Alternative: a memo inside
  `Ready` keyed by tree path. Rejected: a lane worktree's untracked files
  change between picks with no commit, and a path key would hide them
  (`coding-loop/FR-417/S4`).
- **D2. A tree `git` cannot read stays `:unknown`.** The cached value is the
  one `defined/1` returns, `:unknown` included, so a view that cannot be read
  is not retried within one commit; the next commit retries. This keeps the
  watch's answer identical to today's for that commit.
- **D3. Phase times go on the existing summary line.** `Watch.summary/1`
  already prints one line per tick to the journal. The tick records
  `System.monotonic_time(:millisecond)` around its phases (through a clock
  option for tests) and appends `tick=<ms> base=<ms> view=<ms>
  withdraw=<ms> start=<ms>`. No new store, no new event.
- **D4. Not event-driven yet.** A tick reads more than the base: waiting
  runs, claims, live units, staging, orphans. Waking only on a ref change
  would miss those. Once `coding-loop/FR-418` shows which phase dominates on
  the host, a later change can skip an unmoved commit's view refresh or wake
  on a ref change.

## Open question (for the owner)

Should the watch tick less often? The interval is `loop: [interval:]`,
60 s by default. This change does not touch it. Options:

1. Keep 60 s and judge after `coding-loop/FR-417` lands, from the Metric.
   Recommended: the cost found is per tick, not per second, and the fix
   removes it without delaying any start.
2. A longer fixed interval: fewer ticks, slower reaction to an answered ask
   or a finished turn.
3. A backoff when a tick finds nothing moved, reset on any change: cheap on
   a quiet host, needs its own requirement.

## Risks

- A stale reading if the view's files change without a commit change.
  `checkout --force` and `clean -fdx` before each read rule it out; S3 pins
  the commit change.
- The 69% may come mostly from another phase. Task 1.1 measures before the
  cache is written, and `coding-loop/FR-418` keeps measuring on the host.
