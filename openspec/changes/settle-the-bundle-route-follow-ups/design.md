## Context

Risk texts D1 to D3 and the open item on `host_profile.exs.j2` of lane lgcompile-1128 (`~/lanes/lgcompile-1128.md`, sections "Risks, as draft texts" and "Open items"). The code they name is on `lane/lgcompile-1128` at 03222598d; this change starts after that lane is on main.

## Decisions

- D1: the directory is an explicit argument (`cd:` of each `System.cmd("git", ...)`), not a process-local working directory: a BEAM has one working directory for every process, so no lock inside one module can protect another module's relative reads.
- D2: a pack error is the loop host's fault by construction (the seat answered nothing), so it is classed with FR-824's local refusals; it gets no retry, since a pack that failed on a mirror with no commit of the branch fails again.
- D3: the staging grade takes the profile the runner already reads (`HostProfile.reading/0`); a grade passed in by a caller (`opts[:grade]`) is kept as it is.
- D4: the template writes `route_floor` only when the row holds a number of 0 or more, the same guard as `load_per_core`.

## Evidence

- Code read on lane/lgcompile-1128's tip: `lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/gate/bundle.ex:32` (the lock) and `lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/gate/bundle.ex:33` (`File.cd!`), `lagrange@03222598d:packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:337` (`File.cd!` in `pack/3`), `lagrange@03222598d:packages/gatehouse/priv/mix/gate_slot.exs:1089` and `lagrange@03222598d:packages/gatehouse/priv/mix/gate_slot.exs:1136` (`is not asked` texts), `lagrange@03222598d:packages/gatehouse/priv/mix/gate_slot.exs:1415` (git in the working directory), `lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/gate.ex:178` (`route_floor` in `on_host/2`), `lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/watch.ex:2011` (the watch starts a landing in its VM).
- Code read on origin/main: `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/staging.ex:346` (bare `Gate.check/4`), `lagrange@e54eca443:packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2:12` (only `load_per_core`).
- MEASURED by lane lgcompile-1128, not re-measured: of the newest 400 loop gate logs, 89 fell back with `route: check-178 refused the run (exit 1); running here`, 27 of them refusals by 130 itself that the base blamed on check-178. The bundle route's own pack errors are not counted yet; task 2.1 counts them first.
