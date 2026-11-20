Recommended: run it once this change's task 3.1 is on main
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop && mix host.converge --host loop && mix gatehouse.heavy seat --install

# Converge dev1's lane gate and install the Mac's pull agent

From the host repository, with the main checkout's `.env` sourced, run `mix host.converge --check --host loop`. Verify the diff shows the new `lagrange-lane-gate` and `lagrange-prepush` in each loop account's `~/.local/bin` and nothing else unexpected. Then converge, and converge again: the second run reports `changed=0`. On the Mac, run `mix gatehouse.heavy seat --install` in the Lagrange checkout and verify `launchctl list | grep gatehouse-heavy-pull` names the agent. Then run `mix gatehouse.heavy seat --json` on both seats. Record the result under task 6.1 and tick it, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 6.1 of tasks.md.
