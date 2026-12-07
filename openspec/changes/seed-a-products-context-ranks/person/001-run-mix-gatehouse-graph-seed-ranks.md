Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Run `mix gatehouse.graph --seed-ranks` in axonn and reelsberry and paste the ranks the owner accepts; verify `mix gatehouse.graph --check` passes in both.

Task 2.2 of tasks.md.

## Decision

Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accept the ranks `mix gatehouse.graph --seed-ranks` prints in each product as they are, unless `mix gatehouse.graph --check` then fails; a failing edge gets the rank the check names. Reason: the seed reads today's edges, so accepting it changes no behaviour and only starts the ratchet. Running it in Axonn and Reelsberry stays with a person who has their checkouts.
