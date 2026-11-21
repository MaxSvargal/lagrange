Recommended: run it once this change's task 2.1 is on main
Blast-radius: contained
Command: mix lagrange.upgrade TAG

# Raise the RESHER pin of Lagrange and restart its loop

In the RESHER checkout, raise the Lagrange pin to a main commit that holds this change. The product's `mix.lock` pins `lagrange_loop` and `gatehouse` from one commit. Land the pin raise through RESHER's own gates, then restart `mix lagrange.loop watch` in `/home/dev1/loops/resher` on dev1. Read one task gate log under `~/loops/_loop/gates/`: its first line is the route line, and it names the seat that ran the gate. Record the route line, the seat and the wall time as MEASURED in `docs/agents/measurements.md`, tick task 3.1, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 3.1 of tasks.md.
