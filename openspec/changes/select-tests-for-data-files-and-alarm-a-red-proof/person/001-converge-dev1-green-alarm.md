Recommended: run it once this change's task 3.2 is on main
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop && mix host.converge --host loop

# Converge dev1's nightly proof unit and its alarm

From the host repository, with the main checkout's `.env` sourced, run `mix host.converge --check --host loop`. Verify the diff replaces the `ExecStart=-` lines of `lagrange-green-full.service` with one `ExecStart=` of `lagrange-green-all`, adds `OnFailure=lagrange-green-alarm.service` and the alarm unit, and nothing else unexpected. Then converge, and converge again: the second run reports `changed=0`. Run `systemctl --user cat lagrange-green-full.service` and check the lines. Tick task 4.1 once checked, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 4.1 of tasks.md.
