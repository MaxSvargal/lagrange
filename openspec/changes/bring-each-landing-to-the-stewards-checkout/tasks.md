## 1. Bring the steward's checkout to each landing

- [ ] 1.1 Change `deployment/FR-12260/S2` first in `packages/lagrange_host/test/loop_host_self_converge_test.exs`, then let `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge` run the kept play with the tag `steward_checkout` when no role differs, and tag the checkout's tasks in `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml` and their include in `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_self_converge_test.exs` is green.
