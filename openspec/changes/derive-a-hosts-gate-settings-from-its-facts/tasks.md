## 1. Derivation (target: no hand-set capacity knob in the check host inventory)

- [ ] 1.1 Write `deployment/FR-1591/S1` to `S3` first in `packages/lagrange_host/test/loop_host_derived_capacity_test.exs` as a local play with fixture `/proc/stat` readings and meminfo named by role variables, in the way of `packages/lagrange_host/test/loop_host_check_hosts_test.exs`. S1 is red on the base, which renders `LANE_GATE_SEATS=2`. Then add the facts task and the derivation of design D1 and D2, and make the knob defaults empty. Oracle: a stolen share taken over all ticks, idle included, is smaller and gives more than 42 effective cores in S1. {tokens: 40000} {tier: standard}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/capacity.yml -- derive the seats from vCPUs, not effective cores; S1 holds `LANE_GATE_SEATS=5`.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/capacity.yml -- derive over a set knob; S3 holds 3.
- [ ] 1.2 After 1.1, write `deployment/FR-1592/S1` first in the same file, in check mode, then add the `debug` task of design D3. Oracle: a facts task without `check_mode: false` derives from no sample and prints 0% stolen. {after: 1.1} {tokens: 15000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/capacity.yml -- print `derived` for a set knob; S1 fails.

## 2. Gates and measurement

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate derive-a-hosts-gate-settings-from-its-facts --strict` and one 178 lane gate with the `:local_play` tier. Verify each exits 0. {after: 1.2} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
- [ ] 2.2 {needs: host 178} A person runs `mix host.converge --check` for 178 with the hand knobs removed from a copy of its inventory; record MEASURED in design.md the derived values beside the hand values of 2026-11-27. {after: 2.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
