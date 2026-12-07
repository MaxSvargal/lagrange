## Context

`Lagrange.Loop.Runner.run_tasks/3` runs a change's open tasks one after
another in one loop. After a task parks or stalls it puts the change in
`st.held`, but the next iteration only checks `st.depends[task.change]`,
the changes this change depends on, so the next task of the same change
runs anyway. `Lagrange.Loop.Schedule.next/4` takes the first task when no
batch is open, and `ready/1` treats a task removed from the open list as
done whatever its outcome. The approved change
`run-a-task-after-the-tasks-it-builds-on` replaces this with predecessors
that must converge (`coding-loop/FR-465`), dependency parks
(`coding-loop/FR-466`), a re-queue (`coding-loop/FR-467`) and self-lifting
holds (`coding-loop/FR-468`). It is approved, has no task ticked, and waits
on `hold-work-only-for-its-own-cause-and-say-so`, which waits on
`keep-the-inbox-to-decisions`. This change depends on it and closes the
holes the RESHER evidence shows in its text match, plus three gaps around
it: the cold compile after a base merge, the unused warm pool on dev1, and
the silence of a product loop that converges nothing.

## Goals / Non-Goals

Goals: no RESHER task starts on a tree that lacks its predecessor; a coder
says "blocked on 1.1" once, not once per later task; no coder turn runs a
full compile; a waiting later task never keeps an earlier runnable task
from its turn; a repository without `test.tiers` gets a green nightly
proof from a green prepush; a loop that stands still is named within
hours, with a cause.

Non-goals: see proposal.md.

## Decisions

### D1. Numbers, not phrases

The match reads task numbers, not words. RESHER's coders write in English
and Russian, and no two of the 11 asks use the same phrase. A number that
is a predecessor of the parked task and has not converged is a dependency;
a number that is the task itself, a later task, or a converged one is not.
The prefix `blocked: task ID:` is the runner's own text and is cut before
the match. Considered: a fixed list of phrases ("has not landed", "depends
on"). Not adopted: it misses the next wording and a test of it proves
nothing about the next coder.

### D2. Compile in the runner, after the merge

The runner already merges the base at each task start (`bring_base/4`) and
records `base_merged`. The compile goes right after it, through the same
step list `Lagrange.Loop.Worktree.prepare/2` runs, so a seed, a slot and a
merge share one code path and one `prepared` event shape
(`coding-loop/FR-451`). The deadline is the runner's, not the coder's
Bash limit: a first RESHER build took 728 s on 2026-11-17, over the
coder's 10-minute limit and well under 45 minutes. Considered: tell the
coder to run the compile in the background. Not adopted: the turn still
waits, and a compile inside a turn counts against the session's tokens.

### D3. The pool is sized by the turns

A pool smaller than the loops the host may run makes loops wait for a
slot (`coding-loop/FR-447` S3), which would cut Lagrange's throughput. The
host's limit of loops at once is the sum of the accounts' `turns`
(`deployment/FR-375`, 12 on dev1), so that is the default pool. Each
checkout has its own pool, so dev1 keeps up to 12 slots for each product.

### D4. One held item per repository, one class

The orchestrator acts on one cause at a time, so the item names the first
class that holds in a fixed order: a task everyone waits on is the
cheapest to act on, then the park cause most ended runs share (added
2026-12-02, when 91 failed loops in a day stalled RESHER on harness
parks), a red gate next, then capacity, then refusals. It is
held because a closed item with no converged task is the silence this
change removes. It is keyed by repository, not change, so a product with
many standing changes still opens one.

### D5. Hold a task, not its change

`coding-loop/FR-363` held the change so a parked task would not be asked
again in the next run. That goal needs only the task held. Holding the
change also held the earlier tasks the parked one waits for, which is the
deadlock of loop `8c6f3cf9`: 2.1 to 4.3 wait for 1.1, and 1.1 waits behind
them. The hold now covers the waiting task and, through
`coding-loop/FR-465`, the tasks that build on it; everything before it
runs in `tasks.md` order. An answered or stalled task is not waiting, so
it is the first one picked. Alternative considered: clear the waiting runs
of later tasks when an earlier task is answered. Rejected: it throws away
answers the coder may still need.

### D6. Ask the clone whether it has tiers

The nightly step reads `mix help test.tiers` in the refreshed clone rather
than a per-repository setting, so a repository that adds the task later is
covered with no host change, and a typo in a setting cannot silence the
tiers of Lagrange. Alternative considered: a `lagrange_loop_repos` flag for
the tiers. Rejected: one more value to keep in step with the code it
describes. The verdict names `tiers=none`, so a green that ran no tiers is
never read as a full proof.

## Reuse record

- `coding-loop/FR-363` hold of a parked task: adopted per task; its
  change-wide scope is narrowed by D5.
- `deployment/FR-295` nightly proof, `lagrange-green-full` and
  `lagrange-green-failed`: adopted unchanged; only the tiers step is
  conditional (D6).

- `coding-loop/FR-465` predecessors and `coding-loop/FR-466` dependency
  cause: adopted; the match in front of them is replaced by D1.
- `coding-loop/FR-467` backlog pass: adopted; its prefix filter is replaced
  by D1.
- `Lagrange.Loop.Worktree.prepare/2` steps and `Lagrange.Loop.Prepared`:
  adopted for the compile after a merge.
- `Lagrange.Loop.HostProfile.pool/1` and the slots of
  `coding-loop/FR-447`: adopted unchanged; only the role writes `slots`.
- `Lagrange.Loop.Health.stall/3` and its `on_wait` once-only rule
  (`coding-loop/FR-272`): extended with the `no_progress` item beside it.
- `Gatehouse.OpenSpec.Warm` (`mix gatehouse.worktree.warm`,
  `mix gatehouse.worktree.check`, on `land/1117e`): considered for the run
  worktree and not adopted for it; they warm a lane from a sibling
  checkout, while a run worktree is warmed from the seed and slot pool the
  loop already has. Their link check is the same one `Warm.seed_slot/3`
  runs.

## Risks / Trade-offs

- A change written with independent later tasks runs nothing past a
  stalled first task. That is the rule of `coding-loop/FR-465`; the
  `no_progress` item names it within `progress_hours`.
- Disk: 12 slots per checkout. A RESHER slot holds about the size of its
  `deps/` and `_build/test`; `keep-a-hosts-workspace-under-a-ceiling` bounds
  the total. A host short on disk sets `lagrange_loop_slots` lower.
- A compile after every merge costs CPU on a busy host. It runs only when a
  tracked file changed, and an incremental compile is the cost the coder's
  first gate pays anyway.

## Migration Plan

No data migration. The backlog pass of `coding-loop/FR-528` runs at the
first tick after the deploy, as `coding-loop/FR-467` does. `slots` reaches
dev1 at the next converge of the `loop_host` role.

## Open questions

- Group barrier instead of previous task. The owner asked for "group
  order unless the task declares otherwise". `coding-loop/FR-465` already
  makes each task wait for every task before it, which includes every
  earlier group, so the order the owner asked for holds. A looser rule
  would let tasks inside one group run past a parked sibling. Options: (a)
  keep the previous-task chain (recommended: the RESHER coders' asks show
  tasks inside one group build on each other, for example 2.2 on 2.1 and
  4.2 on 4.1); (b) a barrier at group boundaries only, with `{after:}` for
  edges inside a group, as an amendment to `coding-loop/FR-465`.

## Evidence

MEASURED 2026-11-18 on dev1 (`ssh dev1@130.17.17.61`, database
`lagrange_loop_dev1`, read only):

- `task_runs` of `15-build-print-forms-engine`, all in loop `8c6f3cf9` on
  2026-11-16: 1.1 stalled 12:55, 1.2 stalled 14:14, 2.1 waiting 15:31 on a
  first full compile over 10 minutes, then 2.2 to 4.3 waiting between
  16:01 and 17:29, each ask beginning `blocked: task <own id>:` and naming
  1.1 or another earlier task.
- `loops` of 7 days: 158 code loops of `/home/dev1/loops/lagrange`, 24 of
  `/home/dev1/loops/resher`.
- `prepared` events of 7 days: Lagrange 95, all `cold`, mean 1476 s, max
  2346 s; RESHER 3 (`cold` 100 s, `slot` 30 s, `cold` 728 s).
- `~/.config/lagrange/loop_host.exs` holds `database`, `service`,
  `docker_host` and two accounts with `turns: 6`; no `slots`, no `lanes`;
  `~/loops/_loop/` has no `slots/` directory.
- Run units per product: the `settings` row `turns` is 12 (the sum of the
  account turns, written by the role's `turns.yml`); 12
  `lagrange-loop-<8 hex>` run units were active, all of Lagrange; the
  RESHER watch held 9 open `wait` items reading "the machine's limit of 12
  loops at once". The watch's room is that limit less every run unit on
  the host, of any product (`coding-loop/FR-321`), so no setting reserves
  units for one product.
- Host load average 30.5 on 16 cores.
- MEASURED 2026-11-18 (orchestrator, dev1): loop `8c6f3cf9` restarted at
  21:17 and ended `waiting`, exit 10, `held ... waits on a56a271c
  task=2.1`. Run `a8bfbe9f` of 1.1 was answered at 18:09Z and is still
  `stalled`. The parked asks of 2.1, 2.3, 3.1, 3.4, 4.1, 4.2 and 4.3 all
  say 1.1 has not landed, and each "Continue" answer to them was followed
  by a `harness_fault`. Loop `501ac85f` (change 152) is held behind 2.3
  while its 1.1 (`92a9bb00`) is stalled. The `harness_fault` after an
  answer is not explained by this change; it is named here for a separate
  investigation.
- MEASURED 2026-11-18 (orchestrator, dev1): the nightly `green-full` of
  RESHER passed `mix prepush` in 3069 s and then failed with `** (Mix) The
  task "test.tiers" could not be found`;
  `/srv/git/resher.git/lagrange-green-failed` holds `e12babfa`.
