## Context

Measured with the product's own trees, 4247 test files, module closure:

| Two neighbouring trees of one branch | Keys that stay |
|---|---|
| one migration changed (a global) | 0 |
| the same, migrations out of every key | 457 |
| one library file changed, no global | 494 |

So a pass survives a base merge only for the files the closure leaves out, and only where the earlier gate's store is read. A key names no path or host: two seat clones gave the same key to 4247 of 4247 files, so a pass of one host fits the other. Two gates that run at the same time share nothing; that is left as it is.

## Decisions

### Decision 1: two stores that read each other, not one store

`GATEHOUSE_SHARED_PASSES` names the other host's store in each host's gate row. A single store on one host would make every gate depend on that host answering. The merge copies what is lacking and keeps the recorded time: with a new time, two stores would refresh each other's passes for ever and the prune would remove none.

### Decision 2: the wall is `GATEHOUSE_RERUNS_UNTIL`

The lane gate already hands a run this time, the deadline less a sixth of the wall. A plan that ends by then leaves room for a wrong prediction. No new variable and no change to the lane gate.

### Decision 3: parts are cut by the step's own prediction

The queue plan already holds a predicted time for each file, the lanes at once and the load factor. A part's room is the time left times its lanes over its load; another seat's lanes are scaled by its processors. The files of the lowest risk rank come first, so likely failures run on this host. A file that alone is longer than the time left fits no part; it stays here and is named.

### Decision 4: a part is the existing step run with `--files`

A part goes as `precommit-step:test.affected` with `--files`, the way an overload rerun does (`testing/FR-1349`). Such a run is never cut again. It records passes in its own host's store. A seat that does not start its part returns the files, which then run here.

### Decision 5: a host opts in

The lane gate and the `mix` shim set `GATEHOUSE_LOCAL_ONLY=1`, so that one place alone decides where a check runs. A part breaks that rule on purpose, so the host's row must say so with `GATEHOUSE_PARTS=1`. `GATEHOUSE_LOCAL_ONLY=1` alone keeps its meaning. The risk of opting in is two hosts that send each other parts when both are full; a seat with no room is not asked, and a part is never cut.

## Risks

- A prediction from few recorded times is too short, and the selection is not cut. The times a stopped run now keeps close this gap run by run.
- A red local part stops the other parts; the passes they recorded stay on their host.

### Decision 6: the product's migrations stay a global

Leaving `priv/repo/migrations/**` out of every key would keep 457 of 4247 keys over a merge with one migration. It is unsound as a plain deletion: of 213 sampled tests 189 reach the repo module, and 188 of these reach no migration file, so a changed schema would leave their pass standing. The sound form needs a literal glob of the directory in the repo module, and still gains at most those 457 files, the ones that reach no database. No patch is proposed.

## Forward review


### Related changes

`select-tests-by-the-functions-they-reach` decides how many tests a selection holds; this change only runs what it selected. `run-fewer-quieter-gates-within-a-budget` budgets the other steps of the same wall.

### Options

Two-way door: the parts are off unless the host's row sets `GATEHOUSE_PARTS=1`, and the shared store is off unless it names a source. One store on one host was refused (Decision 1), dropping migrations from the keys too (Decision 6).

### Load and time budget

recording a file's times adds one write per finished file; the merge of a store is one listing over ssh with a 5 s connect bound. A part takes a seat another gate could have had, so only a seat with room is asked.

### Complexity

placing the files is one pass over the sorted selection times the number of seats, at most 4400 files and a handful of seats.

### Resource bounds

one part per other host's seat; the file names of a part stay under 100 KB; a part ends by the same wall as the run that sent it.

### Recursion and re-entry

a part runs with `--files` and is never cut again, so two hosts cannot send parts in a circle.

### Failure and degraded mode

a store that cannot be read prints one line and the gate goes on; a part whose seat does not start runs here; a red part fails the step with its output.

### Security and tenancy

no data of a product leaves the check hosts; the keys are hashes and the names are paths of tests. A key that is not a hash is not recorded.

### Public interface

two variables of the gate's environment, `GATEHOUSE_PARTS` and the existing `GATEHOUSE_SHARED_PASSES`; no module is made public.

### Observability

the line `longer than the wall` names the plan, the time left and the parts; `shared passes: N merged` stands in each gate's log.

### Second and third step

set the two variables on both hosts (3.1), then compare how many gates ended without a verdict over a week; if parts stay rare, remove them and keep the recorder.
