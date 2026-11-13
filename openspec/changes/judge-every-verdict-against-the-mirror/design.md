## Context

See proposal.md, Why. `Gatehouse.Base.resolve/1` picks the base ref from
`--base`, `GATEHOUSE_BASE`, `.gatehouse.exs` `base:` or `main`
(`testing/FR-1214`) and prints `base: REF (from SOURCE)` once per run
(`testing/FR-1215`). Its fork logic already reads `REF@{upstream}`. It never
fetches. `Ops.LoopRehearsal.run/2` reads its scope from the `:scope` option
or, when absent, from `LAGRANGE_PREPUSH`; `Ops.Gates.wrap(:prepush, ...)`
sets that variable; the step's `run:` ignores its argv
(`fn _argv -> Ops.LoopRehearsal.run(@root) end`).

## Goals / Non-Goals

**Goals:** a recorded verdict is always about the mirror's main; a step's
verdict is a function of tree and argv only; the line says what was judged.

**Non-Goals:** changing commit-time gates; the rehearsal record format.

## Decisions

- **D1. Fetch at the gate, with a ten-minute age.** For the recorded gates
  the gate fetches `+refs/heads/*:refs/remotes/REMOTE/* --prune` for the base
  branch's remote and uses `refs/remotes/REMOTE/BRANCH`. The age is read from
  `FETCH_HEAD`'s mtime. Ten minutes keeps a land and its rerun from fetching
  twice. *Alternative:* fetch always. Rejected: a gate on a host without
  network then cannot run at all; the age check gives a named refusal.
- **D2. Refuse a behind base, do not move it.** The gate does not
  fast-forward the local branch; it names the command. Moving a branch from
  inside a gate is a HEAD-changing git side effect the caller did not ask
  for. `follow-the-loop-base-upstream` (`coding-loop/FR-268`) moves it for
  the loop.
- **D3. Scope is argv.** The step definition becomes
  `run: fn argv -> Ops.LoopRehearsal.run(@root, scope: Scope.parse(argv)) end`
  with `args: ["--scope", "all"]` in the prepush and land lists; the
  environment branch is deleted. `mix gatehouse.step NAME ARGS...` already
  passes argv.
- **D4. Counts come from the step's result.** A step returns
  `{:ok, %{judged: n, scope: s}}`; `Gatehouse.Gates` prints it. A step that
  does not report a count prints none, so the change is additive.

## Edge cases

- **Concurrent verdicts:** two gates fetching at once is safe; git locks the
  ref updates.
- **Host reboot mid-run:** nothing persists but `FETCH_HEAD`.
- **Stale mirror:** the mirror itself lags its origin: on a loop host the
  mirror is the origin, so the check is exact; elsewhere the refusal names
  the age.
- **Diverged base:** both forks are excluded as today (draft
  `exclude-both-forks-of-a-diverged-base`); the refusal applies only to a
  base strictly behind.
- **Partial batch, notifications lost, wrong classification:** not in this
  change's path.

## Reuse record

- `Gatehouse.Base` (`resolve/1`, `describe/1`, the upstream fork logic).
- `mix gatehouse.step` argv passing; `Gatehouse.Gates` step results.
- `Ops.LoopRehearsal` (`coding-loop/FR-246`, `FR-266`).
- `follow-the-loop-base-upstream` (`coding-loop/FR-268`) for moving the
  loop's base; not duplicated.

## Risks / Trade-offs

- [A person's prepush refuses more often] -> the refusal names one command
  that fixes it; a stale base was a false verdict before.
