## Context

`TaskLedger` already requires a note for a task that carries behaviour and lets `{no-behavior: reason}` stand in for one (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:25`, `:123`, `:143`). The loop ticks a measurement task by editing `tasks.md` only.

## Decisions

- **D1. The tick commit carries the figure.** A `MEASURED <date>` line in the same commit keeps the claim and its evidence in one revision, so a revert takes both.
- **D2. Two homes.** `docs/agents/measurements.md` is where earlier changes record figures (task 2.1 of `openspec/changes/archive/2026-12-29-supersede-queued-ancestors-and-lift-holds-when-their-cause-lands/tasks.md`); the design Evidence is the other. The step accepts either.
- **D3. New ticks only.** The step reads the commit's task diff, so history is not judged again.

## Evidence

- `~/lanes/gatecost-1126.md` F3: "Loop 2f2a041c ticked 2.4, 4.2, 5.2, 6.1, 6.3 and 7.1 with no record. Recommend a task_ledger rule: a `{no-behavior: measurement}` tick needs a `MEASURED` line in the same commit, and a reading tick needs its design edit."
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:25`: the opt-out pattern has no evidence rule.

## Risks / Trade-offs

- [A measurement that cannot yet run] -> the task stays unticked; the rule only blocks a tick.
