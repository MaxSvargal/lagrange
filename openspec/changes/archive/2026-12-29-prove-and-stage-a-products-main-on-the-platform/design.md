## Context

See proposal.md, Why. The role sets one `lagrange_acct_prepush_repo` per
account (`tasks/account.yml:100-106`) and renders one `prepush.env`.
`lagrange-prepush` reads that file, fetches into a seat clone, runs
`mix deps.get` and `mix prepush` in `prepush.slice`, and writes an exit
file. `Lagrange.Loop.Staging` deploys a stable head on a watch tick after
prepush passed on its tree, and `staging: [deploy: ARGV]` replaces
`host.deploy` (`coding-loop/FR-045`, `FR-046`, `FR-309`, `FR-320`).
`lagrange-serve ROW DIR` copies a release, migrates, swaps, probes, rolls
back on failure (`deployment/FR-346`).

## Goals / Non-Goals

**Goals:** a product is proven and staged by the same path as Lagrange,
with no hand script and no watch.

**Non-Goals:** production; product test fixes; a new deploy tool.

## Decisions

- **D1. Settings per repository.** The role loops over the `prepush: true`
  rows and renders `prepush-REPO.env` and seat clones `REPO`, `REPO-2`;
  `lagrange-prepush` takes REPO first and keeps the old one-argument form
  for the first row during migration.
- **D2. The queue, not the seat count, orders runs.** The helper enqueues in
  `mix gatehouse.heavy` (draft `queue-heavy-runs-and-wait-on-them-by-id`),
  so a RESHER prepush waits behind a Lagrange rehearsal instead of running
  beside it, which is what made the load flakes of row 714.
- **D3. The product alias is wrapped.** The run calls `mix gatehouse.run
  prepush` (`testing/FR-1226`), which runs the product's `prepush` alias and
  records the pass by tree; the helper does not reimplement recording.
- **D4. Stage from the stream.** `Lagrange.Loop.Staging` gains an entry
  called by the reactor for a green `prepush` row of a row's main; it runs
  the same deploy path as the watch tick, keyed by commit so the tick and the
  row never deploy one commit twice. For RESHER the deploy ARGV is the
  release build plus `lagrange-serve resher DIR`.
- **D5. Never backwards.** A row whose commit is an ancestor of the staged
  commit is ignored (`git merge-base --is-ancestor`).

## Edge cases

- **Concurrent verdicts:** two green rows for one commit deploy once (D4
  key).
- **Host reboot mid-deploy:** `lagrange-serve` keeps the previous release
  current until the swap; a `lost` deploy row is rerun once by the reactor.
- **Stale mirror:** the prepush fetches the mirror; staging deploys the
  commit the row names.
- **Partial batch:** a batch lands as one main commit; staging sees one row.
- **Wrong classification:** a red deploy is `code` unless its preflight
  exited 75.
- **Notifications lost:** the hold and item persist; the idle alarm covers
  them.

## Reuse record

- `tasks/account.yml`, `tasks/prepush.yml`, `prepush.env.j2` and
  `lagrange-prepush` (`deployment/FR-256`, `FR-259`).
- `prepare-a-products-browser-tier-on-a-loop-host` (`deployment/FR-358`,
  SCR-001) for seat preparation.
- `Gatehouse.GateAlias.wrap` (`testing/FR-1226`).
- `Lagrange.Loop.Staging` and `lagrange-serve` (`deployment/FR-346`).

## Risks / Trade-offs

- [Two products' prepush double the queue] -> the queue orders them; wait
  time shows in `mix gatehouse.heavy status`.
- [A product deploy breaks staging for its testers] -> `lagrange-serve`
  rolls back on a failed probe, and the hold stops the next deploy.
