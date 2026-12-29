## Context

A landing runs from three commands (`mix gatehouse.hotfix.land`, `mix lagrange.ship`, `mix lagrange.land --batch`) and a lane hands its branch over with `mix gatehouse.lane.push`. Each trusted the clone it ran in to have the commit hooks, and none said so when it had not.

## Decisions

- The hooks path is set by the landing, not asked for: a clone made a minute ago is the usual case.
- The guards run over the whole pushed range. Finding which commit no hook has seen needs a record that a clone does not have.
- A red batch is taken apart by branch. One red branch no longer stops the green ones.
- A branch counts as held by patch id, since a cherry-pick changes the hash and nothing else.
- The heal reads `Loop-Run:` alone. `Change:` is missing from the commits a landing makes for derived files.

## Forward review

### Related changes

- `land-every-lane-through-one-queue` (another session): the same landing, its queue in front. This change alters what one landing proves, not who calls it.
- `land-a-green-lane-without-the-orchestrator`: its steward calls `mix lagrange.ship`, which gets the hooks from here.
- `push-a-loop-landing-to-its-mirror`: the item `unpushed:BASE` of `coding-loop/FR-1507` stays apart from the item of a diverged base.
- `hold-a-lanes-push-on-the-cheap-checks-of-its-merge`: built in the same lane, reads the same merge with `main`.

### Options

- Two-way door: extend `hotfix.land`, which every product has. Chosen. Taking it back is one revert.
- Two-way door: a new landing command. Rejected: a fourth way to land.
- Two-way door: refuse a clone without hooks. Rejected: a refusal is one more step written by hand.

### Load and time budget

Setting the hooks is one `git config`. The guards read the range once, some seconds. A dry run compiles the merge as a landing does; a red batch of N branches costs N more merges and static checks, no more than landing them one by one.

### Complexity

One function per rule in `hotfix_land.ex`; no new process, table or setting.

### Resource bounds

The proof of each branch runs in one tree, one after the other, under the seat the command already holds.

### Recursion and re-entry

The landing's own derived commits skip the per-commit gate through `GATEHOUSE_IN_HOOK`, so a hook never starts a landing. A second run over landed branches finds them held and pushes nothing.

### Failure and degraded mode

A guard that is red stops the push and names its finding. A session store that cannot be read counts as quiet, so the `silent` item opens as before. A base without an upstream gets one item and no heal.

### Security and tenancy

No tenant data. The guards that protect paths see more commits than before, never fewer.

### Public interface

No new command or option. `--dry-run` prints a line per branch; the item keys `diverged:`, `heal_unpushed:` and `unfollowed:` replace `unpushed:SHA`.

### Observability

The dry run's lines, the item's text, and the landed event, which holds the run of each commit.

### Second and third step

`land-every-lane-through-one-queue` can call the same proof per branch. Splitting a red `--run-tests` by branch comes after it, if batches still turn red there.
