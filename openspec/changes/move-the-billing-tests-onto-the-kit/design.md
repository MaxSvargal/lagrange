## Context

Part of the owner's 2026-11-30 request to move the platform's own tests onto the kit where it pays off. This is the pilot: the smallest package with a domain, so the method and the numbers are proven on 13 files before the large packages move. The other four package changes depend on it and copy its method; if the report shows no gain here, they are dropped instead.

## Best practices applied

- Characterize before deleting: the base numbers of task 1.1 are written before any test moves.
- Mutation as the oracle: a hand test is deleted only when the mutation survivors of its resource do not grow without it.
- One mechanism per job: actors and tenants through `LagrangeTestKit.Scope`, refusals through the kit's pair, nothing new in the package.
- Never slower, never weaker: `mix gatehouse.migration_report` decides the landing, not the line count.

## Decisions

### D1. Scope over `authorize?: false`

A test with `authorize?: false` checks the action and skips the policy, so a broken policy passes it. Through `LagrangeTestKit.Scope` the same call runs the policy; the derived access matrix covers the cells, and the hand test keeps only the behaviour only it checks.

### D2. Delete by mutation, not by inventory alone

The inventory says a derived example covers a declaration; it does not say the hand test checks nothing more. The survivor count of `mix gatehouse.mutate` over the resource, with and without the test, is the deciding number.

### D3. Mechanical tier

The moves follow one pattern per file, so the tasks carry `{tier: mechanical}` (`coding-loop/FR-1952`); a task whose check fails twice goes on on the coder model.
