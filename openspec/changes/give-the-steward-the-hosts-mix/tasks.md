## 1. The mix of the steward

- [ ] 1.1 Write `deployment/FR-12306/S1` and `S2` first in `packages/lagrange_host/test/loop_host_steward_test.exs`, then link the mix of the loop host in the steward's `~/.local/bin` in `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_steward_test.exs` is green on a machine with Ansible.
