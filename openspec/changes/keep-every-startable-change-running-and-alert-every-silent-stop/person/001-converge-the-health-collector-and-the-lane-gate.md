Recommended: run it right after task 2.2 lands, before the watch units restart on it: the collector then writes the restart, agent and check-load files the health pass reads
Blast-radius: coupled
Command: mix host.converge --check --host ci && mix host.converge --host ci && mix host.converge --check --host loop && mix host.converge --host loop

# Converge the health collector and the lane gate

Who: a person with root on 130 and 178.

1. Converge 178 so `lagrange-lane-gate` carries the `load` verb.
2. Converge 130 so `lagrange-health-units` and `lagrange-health.service` carry the restart, agent and check-load reads, then restart `lagrange-loop-lagrange` and `lagrange-loop-resher`.
3. Check that the gate account on 178 accepts the check-host key of 130 for `lagrange-lane-gate lagrange load`.

Done when: the collector's directory on 130 holds `agents-host.txt` and `checkload-<host>.txt`, and no `unread:` alert names the check host.

Task 3.2 of tasks.md.
