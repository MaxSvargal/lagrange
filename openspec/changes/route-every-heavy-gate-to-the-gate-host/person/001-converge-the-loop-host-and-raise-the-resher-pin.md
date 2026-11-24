Recommended: run it once this change's tasks 2.1 and 3.1 are on main
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop

# Converge the loop host and raise RESHER's Lagrange pin

From the host repository, with the main checkout's `.env` sourced, run `mix host.converge --check --host loop`. Verify the diff shows the new `lagrange-prepush` in each loop account's `~/.local/bin` and nothing else unexpected, then converge. Raise RESHER's `lagrange` ref in `mix.exs` and `mix.lock` to a Lagrange main commit that holds this change, through the pin-raise loop or a person commit in RESHER. Verify the next host prepush unit's log under `/home/dev1/loops/logs` begins with a route line. Record the result under task 4.1 and tick it, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 4.1 of tasks.md.
