Recommended: run it once this change's tasks 1.1 to 3.1 are on main
Blast-radius: contained
Command: mix host.converge --check --host check-178 && mix host.converge --host check-178 && mix host.probe --loop --host check-178

# Converge the hosts whose rows name assets

From each host repository whose rows name `assets` (the check host 178 first, then dev-server), run `mix host.converge --check --host NAME`. Verify the diff shows the browser packages, `lane-gate-REPO.env` with `LANE_GATE_ASSETS` and the new `lagrange-lane-gate`, and nothing else unexpected. Then converge: the run ends on the probe rows, and its `browser` row is `ok`, or `warn` until the first gate run installs the browser. Run RESHER's prepush through `lagrange-lane-gate resher prepush`; its browser tests start. Record the result under task 4.1 and tick it, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 4.1 of tasks.md.
