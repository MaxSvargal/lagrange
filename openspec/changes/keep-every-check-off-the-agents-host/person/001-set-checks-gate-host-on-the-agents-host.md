Recommended: set `checks: :gate_host` in 130's loop host profile through the dev-server-host role, then converge.
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop

# Set checks: :gate_host on the agents host

After this change lands, the loop host profile of 130.17.17.61 (`~/.config/lagrange/loop_host.exs` of each loop
account) gets `checks: :gate_host`. Every check there then goes to 178 and waits for its seat; a gate host down for
over 120 min fails the runs. `GATEHOUSE_LOCAL_ONLY=1` stays the escape hatch.
