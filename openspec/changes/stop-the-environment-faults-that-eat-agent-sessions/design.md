## Evidence

`~/manual/review-1219/agents-help.md` sections 2.1, 2.2, 2.7 and 2.8, window 2026-12-12 to 2026-12-19, 1,551 loop and 229 lane transcripts; the counts in proposal.md are taken from there. `File.cp/3` of Elixir 1.20.4 (its private `copy_file_mode/2`) writes the destination's whole stat after the copy, so a non-owner's copy fails even with group write.

## Decisions

- Phoenix's target is replaced in place (`cp -p`, then `mv`) as `coding-loop/FR-10190` does for the runner, by the turn's account, since a slot's accounts take turns and the file must be the compiling account's. One file, so no per-account `deps/` tree.
- The focus fallback keys on `docker info`, the failure the agents met, and only where `lagrange-lane-run` exists, so a developer machine keeps its local run.
- The task check reuses the guards' load-in-place path of `Gatehouse.StepAlias` rather than a new script: the logic stays in `TaskLedger`, and a checkout with no build still compiles once.
- Skills are links, not copies, so a skill edited on the branch is the one the coder reads; `info/exclude` keeps them out of the status the runner commits from.

## Forward review

### Options

Two-way door: each part is undone by a revert. A per-account `deps/phoenix` copy and a preparation that compiles as every pool account were weighed and left (proposal, Non-Goals).

### Related changes

`let-every-pool-account-work-a-slot-and-a-lane` (`coding-loop/FR-10190`) makes the runner own every `deps/` file at a slot switch; this change covers the one file a pool account's compile copies over afterwards. `cut-the-seat-overhead-of-the-loop-host` keeps the turn from copying `deps/` (`coding-loop/FR-1979`); the one replaced file is named there as its exception. `give-coding-agents-one-platform-tool-surface` names `lagrange.focus` as the coder's proof step; its route is unchanged where docker runs.

### Load and time budget

One `find` on one file and at most one 16 KB copy per turn; one `docker info` (at most 10 s) per local focus run on a loop host; the task check drops a full dependency check; a slot switch makes at most five links.

### Complexity

Six shell lines in the turn script, three functions in `FocusedTests`, one alias function, two functions in `Slot`, one changed guard.

### Resource bounds

The copy is one file; the links are the plugin's skill directories (five today); the `info/exclude` lines are written once per name.

### Recursion and re-entry

A replaced file is the account's, so the next turn of that account skips it. A linked name is skipped while its link stands; the switch's clean removes the links and the next switch makes them again. The exclude lines are appended only when absent.

### Failure and degraded mode

A template file the account cannot replace is named and the compile fails as before. With no seat answering, `lagrange-lane-run` exits with its own code, which the focus run returns. A task check with no build compiles as before. A link that fails is skipped; the skill then fails to resolve as before.

### Security and tenancy

No new privilege: the copy runs as the turn's account in a directory it already writes; links point inside the slot.

### Public interface

`Lagrange.Loop.Slot.link_skills/1` (internal tier); the `gatehouse.openspec.task` row of `Gatehouse.StepAlias.aliases/0`.

### Observability

The focus run prints its `route: no docker here;` line; the turn script names a template file it could not replace on standard error, which the turn log keeps.

### Second and third step

A per-account `deps/phoenix` or a compile proof at slot preparation if the "not owner" class persists after this change; package test configs of a product reaching a socket `PGHOST` in that product's repository.
