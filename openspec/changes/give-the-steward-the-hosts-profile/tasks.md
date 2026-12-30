## 1. Name the profile

- [x] 1.1 Write `deployment/FR-12275/S1` first in `packages/lagrange_host/test/loop_host_steward_test.exs`, then name the owner's profile in `packages/lagrange_host/priv/ansible/roles/loop_host/templates/steward.env.j2`. {tokens: 8000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include local_play test/loop_host_steward_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/steward.env.j2 -- the environment names no host profile
  Caught-by: packages/lagrange_host/test/loop_host_steward_test.exs -- "the steward's environment names the owner's host profile, and a row of its own comes after it"
