## Decisions

The refusal runs in `pre_tasks`, right after the old variable names, because the shared files are written by the roles that follow. It is tagged `always` so a partial `--tags` run gets it too.

Retirement becomes a declared fact, `lagrange_products_removed`, rather than something inferred from an absence. An absence cannot tell a retired product from a neighbour this repository has never heard of, or from an inventory pointed at the wrong address.

`removed.yml` filters on the same list, so a stale generated `site.yml` with the new role stops nothing unnamed.

## Alternatives

Keeping implicit removal and only warning leaves the stop in place. Co-hosting support, with a neighbour list and host ownership, is a larger change and is not needed for this refusal.
