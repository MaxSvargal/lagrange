## Context

On the loop host on 2026-11-09, change
`keep-host-probes-and-role-tests-off-the-real-host` converged all six
tasks. At its finish `loop.rehearsal` failed for a missing
`rehearsal.txt`, the finish opened repair task `finish-1`, and its
coder parked: a coder session cannot rehearse.

In `Lagrange.Loop.Runner` the finish grades a change twice with the
finish gate: once after its tasks converge (red leaves the change
waiting, no repair), and once inside `Lagrange.Loop.Land` after the
archive and a rebase onto the base (red opens repair `finish-N` with
the findings). A rebase onto a base that moved
`packages/lagrange_loop/lib` also makes an earlier rehearsal stale, so
the second grade can fail on the step even when the first passed.

## Decisions

### D1. One wrapper around both gate runs

A private runner function runs the finish gate and, when the only
failing step is `loop.rehearsal` and every change its findings name
(`mix lagrange.loop rehearse NAME`) is the change being finished,
calls `Lagrange.Loop.Rehearsal.run/3` on the worktree with the loop's
agent, agent options and host profile, commits with the runner's
identity and grades again. Both gate runs go through it.

### D2. The outcome replaces the finding

A rehearsal that does not converge returns its outcome text; the
wrapper replaces the step's findings with one finding of step
`rehearsal` that holds it. At the landing it reaches `fix/6`, which
opens the repair task with it; the repair limit and the park after it
are unchanged. When other steps fail too, the wrapper drops this
change's `loop.rehearsal` findings, so the coder gets only what it can
fix, and the next grade rehearses once they are gone.

### D3. The archived directory

After the archive the open directory is gone. `Rehearsal` writes into
`openspec/changes/CHANGE/` when it exists, else into the newest
`openspec/changes/archive/*-CHANGE/`, the order `loop.rehearsal` reads
them in (`read-the-rehearsal-of-an-archived-change`).

### D4. The agent is the loop's

`Rehearsal.run/3` takes `:agent` and `:agent_opts`; the CLI path it
checks for a version is `agent_opts[:executable]`, then `:executable`,
then `claude`. `mix lagrange.loop rehearse` passes neither and keeps
its behaviour. The finish passes its own, so a test drives the
rehearsal's turn with the scripted agent.

## Risks

- A rehearsal spends one turn of the cheapest model per grade it
  fixes; a landing that rebases twice rehearses twice.
- The nested run records its own loop in the database, as `mix
  lagrange.loop rehearse` does.
