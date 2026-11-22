## Context

`Accounts` spreads turns over the accounts a profile lists, each with a
`turns` cap. The steward passes on a schedule and writes metrics
(`Lagrange.Loop.Steward.Metrics`). Idle causes exist as hold rows,
waiting runs, withdrawals and load readings, but nothing adds them up
per account.

## Goals / Non-Goals

**Goals:** one number per account that says how much of the paid
capacity worked, and one item that says why when it did not.

**Non-Goals:** refill; per-seat figures.

## Decisions

- **D1. The steward samples, the watch does not.** The steward runs from
  Lagrange main on the host and sees every repository's loops, so a
  product on an old pin is counted. *Alternative:* each watch. Rejected:
  a watch sees only its repository and runs on that repository's pin.
- **D2. One cause per idle turn.** The cause is the first that applies,
  in the order `load`, `lock_wait`, `gate_wait`, `hold`, `dependency`,
  `ask`, `claim`, `limit`, `no_work`, so the figures add up to the idle
  minutes.
- **D3. The floor is a setting.** 0.6 by default; a person tunes it.

## Risks / Trade-offs

- [A sample between passes misses short turns] -> the share is read in
  turn-minutes from run rows, not from the sample alone.
- [The item repeats the seat item of `coding-loop/FR-564`] -> different
  key and scope; the brief prints both under one heading.

## Migration Plan

No data before the first sample. Rollback: `utilization_floor: 0`.

## Open Questions

- Count a turn waiting on a gate as busy? Recommended: idle with cause
  `gate_wait`, so a slow gate shows as lost capacity.

## Reuse record

- `Lagrange.Loop.Accounts`, the steward's metrics writer, hold and run
  rows, `Inbox.alert/3` keys.

## Forward review

### Related changes

- `keep-each-seat-full-of-coding-sessions`: required, per-seat share.
- `hold-a-stream-only-for-the-parks-its-agents-caused`,
  `wait-for-a-prerequisite-on-the-base-without-a-turn`: remove the top
  causes this measures.

### Options

Two-way door: two settings, an event kind and an item kind.

### Load and time budget

One read of running turns and holds per steward pass.

### Complexity

O(accounts + running runs) per pass.

### Resource bounds

One event per account per pass.

### Recursion and re-entry

n/a.

### Failure and degraded mode

A pass that cannot read an account records `n/a` for it and raises
nothing.

### Security and tenancy

Account names only; no credentials are read.

### Public interface

`metrics` columns, settings, item kind `utilization`. Compatible.

### Observability

The share and causes in `metrics` and `status`.

### Second and third step

A weekly report of lost capacity by cause.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:1-35`,
`packages/lagrange_loop/lib/lagrange/loop/steward/metrics.ex`.
