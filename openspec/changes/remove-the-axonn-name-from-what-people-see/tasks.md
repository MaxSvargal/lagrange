## 1. The definition of done

- [x] 1.1 Widen `OldNames` to every tracked file and report a row that covers nothing. Verify: tests keyed `testing/FR-309/S3`, `testing/FR-919/S1`.

## 2. Names a person or model reads

- [x] 2.1 `Lagrange.Config.product_slug/0`. Verify: tests keyed `platform/FR-083/S1`, `S2`.
- [x] 2.2 DNS labels and cookies take the slug and accept the old value. Verify: tests keyed `platform/FR-083/S3`, `S4`, `deployment/FR-121/S2`.
- [x] 2.3 The MCP server and tool names take the slug and the old server dispatches. Verify: tests keyed `model-access/FR-059/S1`, `S2`.
- [x] 2.4 The language fragment renders the declared name. Verify: test keyed `platform/FR-083/S5`.
- [x] 2.5 The seed takes a declared price list and the shipped list becomes a neutral sample. Verify: tests keyed `billing/FR-034/S1`, `S2`.
  - Operator: a product that calls `seed_plans/0` sets `config :lagrange_billing, :plans_path`; `UPGRADING.md` has the row.
- [x] 2.6 The cgroup, slice, drift, robots, Stripe and Ameriabank names. Verify: the owning package's suite passes.

## 3. Names a host or workspace reads

- [x] 3.1 The serving path moves through the Caddy guard. Verify: test keyed `deployment/FR-121/S1`, and the host suite.
  - Operator: change a product Caddyfile's `health_uri` in a deploy after the first one on this pin; `UPGRADING.md` has the row.
- [x] 3.2 Generated-app variables and env files are written both ways. Verify: tests keyed `deployment/FR-121/S3`, `S4`.
- [x] 3.3 Refs, plan, declaration and scratch paths move with the old read. Verify: tests keyed `deployment/FR-121/S5`, `S7`.
- [x] 3.4 Tooling variables and test containers move. Verify: test keyed `deployment/FR-121/S6`, and the test kit's suite.
- [x] 3.5 The Hex organization branches go. Verify: the four packages resolve and compile, and `mix lagrange.canary`.
- [x] 3.6 The OpenSpec schemas move and leave symlinks. Verify: `openspec validate` on a change saying `schema: axonn`.

## 4. What stays

- [x] 4.1 Settle the dangling citations and list them in `dangling-citations.tsv`. Verify: the citation regex finds only the listed remainders.
  - Decided 2026-10-31: a sentence that leans on the id keeps it and says so in the list. Rewriting it needs the spec that stayed with Axonn, so a rewrite here would guess. `dangling_citations.py` is the lever and reruns if the commit conflicts with the web kit's sibling change.
- [x] 4.2 Reason every remaining row by who reads the name, and delete the dead ones. Verify: `mix precommit`.
- [x] 4.3 Write `packages/lagrange_kernel/UPGRADING.md`, one row per renamed value. Verify: each row in `design.md` D9 has its row.
