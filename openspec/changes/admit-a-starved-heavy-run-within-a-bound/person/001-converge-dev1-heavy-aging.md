Recommended: run it once this change's task 4.3 is on main
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop && mix host.converge --host loop

# Converge dev1's lane-gate entry and gatehouse

From the host repository, with the main checkout's `.env` sourced, run `mix host.converge --check --host loop`. Verify the diff shows the new `lagrange-lane-gate` and nothing else unexpected. Then converge, and converge again: the second run reports `changed=0`. Queued heavy runs keep their place; the loops pick up the new gatehouse at their next restart. Record the result under task 5.1 and tick it once its readings are in, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 5.1 of tasks.md.
