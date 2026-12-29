## Why

A product's main is proven and staged by hand. The `loop_host` role gives
prepush seats to one repository per account: `lagrange_acct_prepush_repo`
takes the `first` row marked `prepush` (`tasks/account.yml:102`), and
`prepush.env.j2` holds one `PREPUSH_REPO`. RESHER's prepush therefore ran
on 2026-11-13 from a hand script outside `prepush.slice`, collided with
rehearsals and flaked (`:sys.get_state` at 5 s, a citext type-cache race on
a fresh database; decision rows 714, 729 and 746). Its browser
dependencies were missing twice (rows 722 and 735; kind 6 counts 6 such
incidents). Staging has `lagrange-serve ROW DIR` (`deployment/FR-346`), and
on 2026-11-13 the owner asked for a staging deploy of RESHER by hand
(row 746): nothing calls it on a green main, because the watch tick that
deploys a stable base (`coding-loop/FR-045`, `FR-309`) does not run for the
RESHER row, which is `watch: false`.

## What Changes

- **Every `prepush: true` row gets seats** (`deployment/FR-360`). The role
  writes one prepush env per repository and gives each its seats, and the
  seat is prepared at run start (`npm ci`, browser install) as SCR-001 of
  `prepare-a-products-browser-tier-on-a-loop-host` says.
- **A product's prepush runs through the platform** (`deployment/FR-361`):
  `lagrange-prepush REPO BRANCH SHA` enqueues it in the heavy-run queue in
  `prepush.slice`, wraps the product's own prepush alias so its pass is
  recorded (`testing/FR-1226`), and writes its verdict row.
- **A green product main is staged** (`coding-loop/FR-361`). A green
  prepush row of a row's main, with the row's `serve:` set and no `staging`
  hold, runs the row's `staging: [deploy: ARGV]` (build the release, then
  `lagrange-serve ROW DIR`) once per commit, from the verdict stream, with
  no watch needed. A failed deploy sets the `staging` hold and opens an item
  as `coding-loop/FR-046` says.

## Non-Goals

- Production deploys.
- Fixing RESHER's flaky tests; they were fixed in `a513f8d` (row 746) and
  the reactor of `act-on-every-red-verdict-at-once` handles the next ones.
- Changing `lagrange-serve`; it is called as it is.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-360` (seats per row), `deployment/FR-361`
  (product prepush through the queue).
- `coding-loop`: `coding-loop/FR-361` (stage a green main from the stream).

## Impact

- lagrange_host: `tasks/account.yml`, `tasks/prepush.yml`, `prepush.env.j2`
  per repository, and `lagrange-prepush` taking a repository argument.
- lagrange_loop: `Lagrange.Loop.Staging` reacting to verdict rows besides
  the watch tick.
- gatehouse: `mix gatehouse.run GATE` wrapping a product alias
  (`testing/FR-1226`, draft `record-a-pass-from-a-products-own-prepush`).
- Depends on `queue-heavy-runs-and-wait-on-them-by-id`,
  `act-on-every-red-verdict-at-once`,
  `record-a-pass-from-a-products-own-prepush` and
  `serve-a-loop-rows-staging-from-the-loop-host`, and on
  `prepare-a-products-browser-tier-on-a-loop-host`, which is still on branch
  `lane/browser-cache` and joins `depends_on` when it lands.
