## Context

Two verdict stores use two words for a pass. The checkout's store
(`Gatehouse.Verdicts`) writes `ok` and `failed`
(`packages/gatehouse/lib/gatehouse/verdicts.ex:7`). The host stream
(`Lagrange.Loop.Verdicts`, `deployment/FR-359`) is written by
`lagrange-verdict`, whose `end` verb maps exit 0 to `green`, 130 to
`cancelled` and any other exit to `red`, unless a `status=` override is given
(`lagrange-verdict:140-141`); `lagrange-canary` is the only writer that passes
`status=ok` (`lagrange-canary:58`).

`Staging.from_verdict/3` (`coding-loop/FR-361`, approved change
`prove-and-stage-a-products-main-on-the-platform`) is called only by the
steward's `deploy` action (`host_actions.ex:46`), which hands it the host row.
Its guard `row["status"] != "ok"` (`staging.ex:126`) therefore refuses every
row it is given on a host. Three other readers of the same stream already
take both words, each with its own list: `steward.ex:371`,
`steward/chain_waiter.ex:134`, `steward/metrics.ex:110`.

## Goals / Non-Goals

**Goals:** a green host `prepush` row of main deploys staging through the
steward; one place says which statuses are a pass.

**Non-Goals:** one status vocabulary for both stores; see the proposal.

## Decisions

- **D1. One predicate on the host stream's module.**
  `Lagrange.Loop.Verdicts.passed?(row)` is true when `row["status"]` is
  `green` or `ok`. `from_verdict/3` calls it, and the three readers that
  already list both words call it instead of their lists. *Alternative:* add
  `"green"` to the guard in `staging.ex` alone. Rejected: a fifth copy of the
  list is how the fourth one came to differ.
- **D2. The test row is the host's row.** The new scenarios build the row
  the way `lagrange-verdict end` writes it (`row`, `id`, `gate`, `commit`,
  `status: "green"`, `exit: 0`), so the test fails if staging and the host
  writer drift apart again. The existing `"ok"` rows of the `FR-361` tests
  stay: the checkout's word must keep staging too.

## Risks / Trade-offs

- [A `cancelled` or `lost` row read as passed] -> the predicate names the
  two pass words only; S2 pins that a `red` and a `cancelled` row wait.
- [A caller relied on `from_verdict/3` refusing host rows] -> none does; its
  only caller is the steward's `deploy` action.

## Migration Plan

No data change. The first steward pass after the host converges deploys the
newest green main row the policy matches, once, as `coding-loop/FR-361`
already bounds (one deploy per commit, none for an older commit). Rollback:
revert; rows stay valid.

## Open Questions

None.

## Reuse record

- `Lagrange.Loop.Verdicts` (the host stream's reader) gains the predicate;
  no new module.
- `Lagrange.Loop.Staging.staged/4` and its once-per-commit and ancestry
  checks are kept as they are.
- The test case and host stub of
  `packages/lagrange_loop/test/lagrange/loop/staging_from_verdict_test.exs`.
- Considered and not used: `Gatehouse.Verdicts`, the checkout store, which
  never holds `green`.

## Forward review

### Related changes

- `prove-and-stage-a-products-main-on-the-platform`: owns `coding-loop/FR-361`;
  this change makes its trigger row the host's.
- `steward-the-loop-host-by-a-written-policy`: owns the `deploy` action; not
  changed.
- `read-one-prepush-verdict-per-tree-at-staging`: changes the staging tick's
  read of the checkout store; no overlap.

### Options

Two-way door: one predicate and its callers.

### Load and time budget

None added.

### Complexity

Constant per row.

### Resource bounds

None.

### Recursion and re-entry

None.

### Failure and degraded mode

Unchanged: a refused row still answers `{:waiting, reason}`.

### Security and tenancy

None; the deploy command and its hold are unchanged.

### Public interface

`Lagrange.Loop.Verdicts.passed?/1`, an internal-tier function.

### Observability

The steward's action result reads "deployed C" where it read the refusal.

### Second and third step

If a later change gives both stores one word, the predicate is the one
place to narrow.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/staging.ex:117-133`,
`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:43-53`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-verdict:136-145`.
