Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Retire the scratchpad scripts `bootstrap.sh`, `loop-start.sh` and `pg18-switch.sh` (design Context lists where each of their acts now lives), remove each account's superseded `~/.profile.loop` and the line that sources it, and in RESHER shrink `docs/agents/dev-server.md` to the declaration, the converge, the probe and `run --detach`. Verify a RESHER loop starts on `dev1` with `mix lagrange.loop run CHANGE --detach` and no script. {no-behavior: retirement and a doc edit}

Task 9.2 of tasks.md.
