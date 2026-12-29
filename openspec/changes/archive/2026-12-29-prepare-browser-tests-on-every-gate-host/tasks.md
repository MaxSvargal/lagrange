## 1. The lane gate prepares a row's assets

- [x] 1.1 `lane-gate.env.j2` writes `LANE_GATE_ASSETS` and `LANE_GATE_BROWSER`; `lagrange-lane-gate` keeps `<assets>/node_modules` out of both cleans and runs the browser preparer after `mix deps.get` (`deployment/FR-496`). Verify: `mix test test/loop_host_lane_gate_assets_test.exs --include local_play`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- both cleans without `-e "$assets/node_modules"`
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_assets_test.exs -- "a second run on the same lock file keeps node_modules and installs nothing"

## 2. The browser's system libraries

- [x] 2.1 `browser_deps.yml` installs `lagrange_loop_browser_packages` when a row names `assets`, before `apparmor_browser.yml`, whose read-back then fails a browser that lacks a library (`deployment/FR-498`). Verify: `mix test test/loop_host_browser_deps_test.exs`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml -- the import of browser_deps.yml removed
  Caught-by: packages/lagrange_host/test/loop_host_browser_deps_test.exs -- "a row with assets installs the browser's system libraries before the sandbox read-back"

## 3. The probe starts the browser once

- [x] 3.1 `LoopProbe` sends a `browser` spec when a row names `assets`; `probe-loop.sh` starts the headless shell and names the libraries it lacks (`deployment/FR-499`). Verify: `mix test test/host_probe_loop_test.exs`.
  Fault-injection: packages/lagrange_host/priv/bin/probe-loop.sh -- the branch that names the missing libraries never taken (`elif false`)
  Caught-by: packages/lagrange_host/test/host_probe_loop_units_test.exs -- packages/lagrange_host/test/host_probe_loop_test.exs -- "a browser that lacks a shared library fails naming it, with the converge as the next step"

## 4. On the hosts

- [x] 4.1 {person: person/001-converge-the-browser-hosts.md} {no-behavior: a converge of real hosts; the logic is graded by 1.1 to 3.1} Converge the check host 178 and the loop hosts from their host repositories (`mix host.converge`, a dry run first), then RESHER prepush through the lane gate passes its browser tests. {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} `mix precommit` and `mix prepush` on the check host through `lagrange-lane-gate lagrange`.
  Precommit: green on 178.172.172.255, `lagrange-lane-gate lagrange precommit`, base 37a4ef76, tree 91f6d508850e, 2026-11-21. This is the gate of record for the lane commit, made while the Mac's load was 14 or more. Prepush: green on 178.172.172.255, `lagrange-lane-gate lagrange prepush`, run 20261121T182240Z-3643196, base 1f2410118, tree 4829c144f885, 2026-11-21; landed as 93997f804. Check host 178 converged at that pin (check-host-178 67cfdea), and RESHER run 20261121T192259Z-4165972 on seat resher-7 printed `changed: npm`, `changed: browser` and the probe line `playwright: the browser launches`.
