## ADDED Requirements

### Requirement: `deployment/FR-2640` - the mix shim's run here stays in its caller's unit

`lagrange-mix` (`deployment/FR-1676`, `coding-loop/FR-1919`) SHALL start a
run on this host, its fallback run and its warm run alike, as a process of
its caller's own cgroup, at `nice -n 19` and with the caller's
`ERL_AFLAGS`. It SHALL NOT move that run into a new `systemd-run` scope or
slice. Stopping the caller's systemd unit therefore stops the run with it
(`coding-loop/FR-475`).

#### Scenario: a fallback run stays in the caller's cgroup {#deployment/FR-2640/S1}
- **GIVEN** a stand-in `systemd-run` that records each call, and every check host refusing as busy while this host has room
- **WHEN** `lagrange-mix test` runs
- **THEN** the stand-in `systemd-run` was never called, the run ran under `nice -n 19`, and the stand-in mix saw `LAGRANGE_MIX_RUN=fallback:PID`

#### Scenario: a warm run stays in the caller's cgroup {#deployment/FR-2640/S2}
- **GIVEN** the same stand-in and a light gate that the primary refuses as busy
- **WHEN** `lagrange-mix format --check-formatted` runs
- **THEN** the stand-in `systemd-run` was never called and the warm run ran under `nice -n 19`
