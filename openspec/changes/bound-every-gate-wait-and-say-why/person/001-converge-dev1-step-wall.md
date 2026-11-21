Recommended: run it once this change's task 2.2 is on main
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop && mix host.converge --host loop

# Converge dev1's lane-gate step wall time

From the host repository, with the main checkout's `.env` sourced, run `mix host.converge --check --host loop`. Verify the diff adds `LANE_GATE_MAX_S_STEP=1800` to `lane-gate-lagrange.env` and changes nothing else unexpected. Then converge, and converge again: the second run reports `changed=0`. Running lane-gate units keep their wall time; the next step run reads the new one. Tick task 4.1 once checked, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 4.1 of tasks.md.
