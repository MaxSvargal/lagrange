## Decisions

**D1: the host declares, the file explains.** The list of products a host builds is host data (`lagrange_loop_canary_products`), because only the host knows what it carries. The reason a product is absent is product data (`elsewhere:` in `ops/canary.exs`), because it is the same on every host and a person reading dev1's log needs it there. The list takes names only: no address, no key, so the loop rows' credential refusal stays untouched.

**D2: in-repo products are always built.** A `path:` product is a directory of the checkout; it needs no fetch and no host carries it or not. The list restricts git products only. A blocking product left out of the list fails, since a check that blocks fails when it cannot reach its verdict (`testing/FR-924`); today only the `example` product is blocking and it is in-repo, so no host is affected.

**D3: an expected absence is not a status.** The line is printed from `run/3` and never reaches `outcome/3`, so it makes the step neither `warned` nor `skipped`. A new result status `:elsewhere` carries it. `removed/2` prints `unchecked, not on this host` for such a product instead of fetching it, and `stamp/1` leaves it out, because `in_push/1` filters by the host's list once, for both.

**D4: warn when a declared product does not fetch.** With the variable set, `skipped fetch` becomes a `warned` outcome (the same `{:warned, _}` as a failed product), because the host said it should build the product. Without the variable a failed fetch stays `skipped`, which is right on a developer machine without network or key (`testing/FR-923`). The existing mirror lookup is untouched; the mirror dir only changes where a declared product is fetched from.

**D5: where Axonn is checked, from the code.** Read 2026-11-16: `.gatehouse.exs` runs `mix lagrange.canary` as a prepush step, so every machine that runs `mix prepush` builds all products of `ops/canary.exs` unless this change restricts it; the operator's Mac has the key and builds Axonn. `mix lagrange.upgrade` runs the product's `mix precommit` at the new pin (`platform/FR-075`). The `elsewhere:` text for Axonn says exactly those two.

## Reuse record

- `Ops.Canary.products/2` and its `LAGRANGE_CANARY_MIRRORS` mirror lookup, extended with a second filter, not replaced.
- `PREPUSH_MIRRORS` to `LAGRANGE_CANARY_MIRRORS` plumbing in `prepush.env.j2` and `lagrange-prepush` (`deployment/FR-256`), copied for the new variable.
- `LagrangeHost.LoopRows` refusal style.
- `deployment/FR-305` (`checkout: false` rows) is not needed: no mirror-only row is added.

## Alternatives

- A mirror-only `axonn` row on dev1, a person's push of Axonn `main` to `/srv/git/axonn.git`, and a list of sources in `ops/canary.exs` (the first draft). Refused by the owner: Axonn is not held on dev1. The row already exists as `checkout: false` (`deployment/FR-305`), so it stays an option for a product a host does carry.
- Removing Axonn from `ops/canary.exs`. The operator's Mac would lose the check that builds it at every pushed Lagrange commit.
- A per-product `hosts:` list inside `ops/canary.exs`. It puts host names into a file every host reads, and a new host would need a Lagrange change.
