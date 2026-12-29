## Context

See proposal.md, Why. `Gatehouse.Tests.Lanes.affected_lanes/4` groups
each base lane's selected files by rank (`Risk.groups/3`), turns each
rank into items (`items/3`, `cut/4`, `merge_below/3`) and sorts all items
by `{rank, -recorded_ms, name}`. `testing/FR-1304` merges only inside one
call of `cut/4`, so one directory and rank.

## Evidence

MEASURED 2026-11-17 (test speed research, sections 1.3 and 1.4; the
sources are the Mac lane logs `/tmp/gl-<pid>-<n>/<item>.log`, the gate
event log and dev1 `~/loops/logs`, read that day):

| Measure | Value |
|---|---|
| Mac idle, start per item (lane wall less ExUnit time), median | 1.3 to 1.9 s |
| Mac beside another heavy step, median | 15 to 33 s |
| dev1 full suite, median / p90 | 8.5 s / 52.8 s |
| Items under 10 s of ExUnit time, five Mac runs | 28 to 41 of 46 to 75 |
| Tail after the last item of 10 s or more | 105 to 126 s |

Not yet measured: the overhead per directory in one run (the step report
prints none today). Task 1.1 adds it, and task 4.1 records the
`MEASURED` lines for the floor.

## Goals / Non-Goals

**Goals:** fewer admissions and starts for small work; the failing file
and its rank still named; what the gate proves unchanged.

**Non-Goals:** see proposal.md.

## Decisions

### D1. Merge after the sort, per directory, kind and environment

`merge_across_ranks/2` runs on the items `affected_lanes/4` has built,
before its sort. Items group by `{app_dir, kind, env}` where `kind` is
`:pooled`, `{:fixed, index}` or `:alone` and `env` is the item's env
without `MIX_TEST_PARTITION`. A group's items below the floor sort by
rank and then pack greedily into merged items of at most the floor; an
item at or above the floor stays. A fixed partition keeps its partition
number and, as `Risk` says, never runs beside itself, so it merges only
with its own partition's items. A pooled merged item gets its partition
when it starts, as any pooled item.

Alternative: merge before the cut, over all files of a directory. Rejected:
the cut's share logic, long files and fixed bins would all change; a merge
of finished items touches only the queue's end.

### D2. The merged item runs at the lowest rank, with the file ranks kept

The item's rank is the lowest of its parts, so a likely failure still
starts early. The delay a rank 0 file suffers from higher-rank files in
its item is at most the floor's predicted time (at most 60 s). The check
map of each item (`Process.put(:gatehouse_queue_plan, ...)`) gains a
`ranks` map of file to rank; the report that names a failing file reads
its rank from there. Files go to `mix test` in rank order; ExUnit starts
modules in the order given for serial modules, and async modules start as
the scheduler allows, so the order is a start order, not a guarantee.

Alternative: never merge an item at rank 0 or 1 with others. It protects
the speed of the first red but leaves the likely-failure set unmerged,
which is where a change's few files sit already. Open question 1.

### D3. The floor is ten starts, held between 10 and 60 s

An item whose ExUnit time is under ten times its start pays under 10% of
its wall for starting; that is the share the Mac idle runs already have
(about 10% of lane-seconds, research 1.3). The Mac idle median of 1.3 to
1.9 s gives 13 to 19 s, near the existing `item_floor` of 20 s;
dev1's 8.5 s gives 60 s after the bound. The upper bound of 60 s keeps the
delay of D2 and the loss of parallel width small; the lower bound of 10 s
keeps one lucky fast boot from switching the merge off. The median of the
last five matches the five-lane window of `testing/FR-1244`'s ratio. With no
record the floor is the `item_floor` seconds, so the first run after the
change behaves as today within one rank and merges across ranks at 20 s.

### D4. Overhead is recorded as a store row

`Gatehouse.Tests.Store` keeps the last five overheads per directory next
to the lane durations (`Store.durations(store, :lane)` is the model). A
lane's overhead is its wall less the ExUnit "Finished in" time, both
already known where the lane ends. The step report prints one line per
item and a count of items under 10 s.

## Risks / Trade-offs

- A merged item that fails costs the run of all its files (below the
  floor, at most 60 s), where split items would have run in parallel. The
  step reruns failures alone as before (`testing/FR-1006`).
- Merging reduces the lanes at once; with the idle cores of
  `testing/FR-1242` that is the intended trade, since the removed lanes
  were mostly start.
- Overlap: `lane/test-lanes-fast` edits the lane run and compile code of
  the same file; this change stays in the queue builder.
