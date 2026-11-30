## Context

`coding-loop/FR-870` runs `land: [rehearsal_set: ARGV]` in the train
worktree. Until the lander runs trains, the bridge runs the same thing:
copy a build, `deps.get`, then `mix run` a script that calls the
`loop.rehearsal` judgment at `--scope all`. The judgment first checks
the changed paths against `@accounting` and the `agent/` directory
(`ops/lib/loop_rehearsal.ex:23`) and returns the note "the diff touches
no loop accounting file" when none matches (`ops/lib/loop_rehearsal.ex:97`).

## Evidence

Trainq event lines, 2026-11-26 (UTC):

| train | REHSET | REHSET-OK | seconds | computed |
|---|---|---|---|---|
| train38-1126 | 02:48:38 | 03:01:45 | 787 | [] |
| train39-1126 | 03:59:08 | 04:11:14 | 726 | [] |

The set's log for train38 holds 172 compile lines, under `nice -n 10`
and `+S 2`, and ends `rehearsal: fires=false ... set=0`. On the gate
host, lane trainspeed-1126 measured one `precommit-step:loop.rehearsal`
of main at 27 s (load 12.6).

The bridge shortcut of lane trainspeed-1126 gave the empty set with
`on=shortcut secs=0 computed=[]` in its sandbox test t1 (`~/orch/trainspeed-1126.md`,
"Per item", item 1); it reads the rule lines as text from the train's
`ops/lib/loop_rehearsal.ex`, the reading D2 below makes a file format.

## Decisions

**D1. Match paths before any build.** `git diff --name-only BASE...HEAD`
and a glob match cost well under a second on this repository. The full
judgment runs only on a match.

**D2. The accounting paths live in a data file both sides read.** A copy
of the list in the lander would drift from `Ops.LoopRehearsal`. The file
is plain terms read with `:file.consult/1`, so no compile is needed.

**D3. Record why the set is empty.** The event names the reason, so a
reader can tell the shortcut from a computed empty set.

## Risks

- A new accounting file added to the step but not to the data file:
  removed by D2, since the step reads the same file.
