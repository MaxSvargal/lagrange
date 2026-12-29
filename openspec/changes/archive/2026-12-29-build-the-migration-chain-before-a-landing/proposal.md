## Why

Two faults on RESHER on 2026-12-18 and 19 (lane rsmigfix-1219, report
`~/manual/lanes-1218/rsmigfix-1219.report` on gate@178; see design.md,
Evidence):

1. Parallel lanes landed by merge and compile. Each lane's migrations built
   alone, but the merged order did not: `42703 column "tenant_id" referenced
   in foreign key constraint does not exist` in
   `20261217194840_add_budgets.exs`. The test kit could not build its
   template, and every product test was red for about 20 hours. No step of
   the landing built the merged chain.
2. A lane account's build root `_build/as-USER` was seeded by copying
   `_build/test`. Its relative `priv` links pointed one directory too high
   (27 broken, e.g. localize's `currency_codes.etf`). The loop's turn script
   repoints them (`coding-loop/FR-10191`), but a lane session started
   another way does not run that script.

## What Changes

- `mix lagrange.ship` builds the migration chain of each project whose
  migrations the merged branch changes. It runs on a scratch database
  through that project's test helper, the test kit's template build, before
  the push. A branch whose chain does not build stays off `main`, and the
  red names the first migration in the error's stack
  (`coding-loop/FR-10242`).
- The plugin's SessionStart hook repoints each link of the session's build
  root under `_build` (`MIX_BUILD_ROOT`) that resolves to nothing, to what
  the checkout's own link names (`testing/FR-9333`).

## Impact

`ops` (`Ops.Ship`, `mix lagrange.ship`) and `packages/gatehouse_openspec`
(the plugin's `session-start.sh`). A product that lands without
`mix lagrange.ship` gets no guard from this change.
