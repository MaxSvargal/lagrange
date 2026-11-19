Recommended: run it once this change's tasks 2.7 and 3.2 are on main
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop && mix host.converge --host loop

# Converge dev1's lane-gate entry

From the host repository, with the main checkout's `.env` sourced, run `mix host.converge --check --host loop`. Verify the diff shows the new `lagrange-lane-gate` and the wall-time and orphan lines in each `lane-gate-REPO.env`, and nothing else unexpected. Then converge, and converge again: the second run reports `changed=0`. Runs already holding a seat keep running; one whose parent is pid 1 (its client gone) is freed by the next claim. Record the result under task 4.1 and tick it once its readings are in, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 4.1 of tasks.md.
