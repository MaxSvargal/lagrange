## Why

A policy entry that deploys staging on a green `prepush` row never deploys.
The steward's `deploy` action calls `Lagrange.Loop.Staging.from_verdict/3`
with the trigger row of the host's verdict stream
(`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:43-53`).
That stream is written by the loop host's `lagrange-verdict`, which gives a
run that exits 0 the status `green`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-verdict:140`).
`from_verdict/3` takes only the status `ok`
(`packages/lagrange_loop/lib/lagrange/loop/staging.ex:126`), the word of the
checkout's own store (`packages/gatehouse/lib/gatehouse/verdicts.ex:7`), so
every host row answers "the row is not a green prepush row of a commit" and
the action ends in an error. The steward's own trigger test already reads
both words (`steward.ex:371`), as do `steward/chain_waiter.ex:134` and
`steward/metrics.ex:110`, so the policy matches the row and only the deploy
refuses it. The tests of `coding-loop/FR-361` build their row with `"ok"`
(`packages/lagrange_loop/test/lagrange/loop/staging_from_verdict_test.exs:27`),
so none covers a row as the host writes it.

## What Changes

- **A host `green` row stages (`coding-loop/FR-602`).** `from_verdict/3`
  takes a `prepush` row whose status is `green` or `ok` as passed. The two
  words are read by one predicate, `Lagrange.Loop.Verdicts.passed?/1`, which
  the steward, the chain waiter and the steward metrics also call in place of
  their own lists.

## Non-Goals

- Renaming a status in either store. `ok` stays the checkout's word and
  `green` the host's; old rows keep their meaning.
- The staging step's own read of the checkout store (`staging.ex:283-291`);
  `read-one-prepush-verdict-per-tree-at-staging` changes that read.
- The idle red alarm and the verdict reactor, which read `green` only
  (`idle_red_alarm.ex:93`, `verdict_react.ex:73`). Only `lagrange-canary`
  writes `ok` to the host stream (`lagrange-canary:58`), and neither reader
  acts on a canary pass; they stay as they are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `staging-deploy`: `coding-loop/FR-602` (added).

## Metric

- Steward `deploy` actions on a green host `prepush` row that end in "the
  row is not a green prepush row of a commit": every such action on the
  base (read from the steward's shadow and action log by task 2.1). Target 0.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Verdicts` (`passed?/1`),
  `Lagrange.Loop.Staging.from_verdict/3`, `Lagrange.Loop.Steward`,
  `Lagrange.Loop.Steward.ChainWaiter`, `Lagrange.Loop.Steward.Metrics`.
