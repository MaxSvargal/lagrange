## Context

178 runs the lane gates of the lanes it hosts and is their first check host; 130 is the second. The owner allows 130 only as an overflow, under 80% CPU (grant 26, 2026-12-05).

## Decisions

- D1. The seat's answer is the one source of truth for "busy". The entry already refuses with 75 when the host's load net of steal is over its bound or its CPU pressure is (`deployment/FR-1586`, `deployment/FR-2027`); the client does not read the load again. 255 counts as busy for passing the run on, as `lagrange-mix` counts it.
- D2. A further host is asked with `--fallback`, so its entry applies the 80% ceiling of `coding-loop/FR-1919`. The 5 points to 85% are that change's margin (its design D2); no second test here.
- D3. Every host gets the first row's key, as `lagrange-mix` does (`admit-a-fallback-run-under-a-cpu-ceiling`, Non-Goals).
- D4. Busy-wait off goes in `lagrange-as`, the one way the roles start a toolchain command as an account, not in each caller: it resets the environment, so a flag set by its caller never reached the VM. The login shell gets a host-wide profile file, which covers every pool account with one file and no per-account list. Releases start from systemd units, not login shells, so `testing/FR-908`'s "releases carry neither" holds.
- D5. The default wall time is the heavy wall time of a lane-gate seat, 14400 s (`lagrange_loop_lane_gate_max_seconds.heavy`, `deployment/FR-448`), so a run is bound the same whether it reaches the queue through a seat or through `lagrange-prepush`.
