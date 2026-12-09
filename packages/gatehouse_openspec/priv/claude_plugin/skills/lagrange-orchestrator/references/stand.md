# The stand: scripted runs, live runs, scores and tuning

The stand (`mix lagrange.stand`) plays the loop against a simulated world.
Use it to prove a loop change before it reaches a host, and to measure a
setting before the loop keeps it.

## Scripted runs

`mix lagrange.stand run [SCENARIO...]` plays the scripted catalog. It spends
no money and touches no account. Run it after any change to the runner, the
health pass or the agent adapter, and before you lift a hold that a stall
caused. A scenario that fails names why and which run is stuck. A scenario
marked `open:` stays red until its fix lands (`coding-loop/FR-2189`).

## Live runs

`mix lagrange.stand run SCENARIO --live --budget USD` runs the real agent
CLI as the coder. The reviewer stays scripted. The run refuses to start
without a positive budget, when a model it uses has no price in
`loop: [budget: [prices:]]`, or when `CLAUDE_CONFIG_DIR` points at a loop
account. A live run uses its own sign-in, never a loop's. Each call is
priced as it streams. The call that takes the spend past the budget halts
the session, and the report says `budget` with the dollars spent
(`coding-loop/FR-2190`).

A live run is worth its budget only when the question is about the model
itself: a new model, an effort level, or a prompt change that scripted
replies cannot show. For runner logic, use the scripted catalog.

## Reading the report

`mix lagrange.stand report [--scenario NAME] [--window 14d] [--compare KEY]`
scores the finished loops in the store (`coding-loop/FR-2191`). Each line
shows the group's size, dollars per landed task, send-backs per change,
turns per run, seconds per run, and liveness failures. `--compare KEY`
prints one line per value of a setting, such as `coder_effort`, and then
the change of each figure. A group of fewer than 5 runs is marked
`(too few)`. Do not decide on a group that small.

## Tuning under a guard

`mix lagrange.stand tune KEY=VALUE --guard METRIC<=LIMIT [--runs N]` sets
one of `coder_effort`, `coder_model`, `planner_effort` or `planner_model`
for the next turns (`coding-loop/FR-2192`). The health pass scores every
finished run that read the new value. The first run past the guard
restores the old value, records `tuning_reverted`, and raises
`tuning:KEY`. After N runs within the guard (default 10), it records
`tuning_kept` and the value stays. A key has at most one open tuning.
Before you tune a key again after a revert, read
`report --compare KEY`.
