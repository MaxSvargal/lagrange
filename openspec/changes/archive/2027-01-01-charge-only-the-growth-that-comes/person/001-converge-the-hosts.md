# Converge the check hosts and the loop hosts, and give the loops the new runtime

`lagrange-lane-gate` is a file of the `loop_host` role and `Gatehouse.HeavyRun.Room` is part of the loops' runtime, so the new count holds on a host only after its next converge and its loops' next start. Until then each counts as before, which holds more back and admits nothing too early. An agent does not converge hosts.
