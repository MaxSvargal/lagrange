## 1. Merge the packages

- [x] 1.1 Write `deployment/FR-405/S1` to `S3` first in `packages/lagrange_host/test/base_packages_test.exs`: the loop play's extra packages are the kernel's, a registered extension's and the product's, each once; no generated play sets `lagrange_base_host_packages`; the apt task sums the three variables. Red while the list is hard-coded in `playbook.ex` and the task sums two. Then read `packages:` in `LagrangeHost.Playbook`, move the kernel's four packages to its `roles.exs`, add `lagrange_base_host_packages: []` to the base defaults and the sum to the apt task, and record the pattern in `usage-rules/hosts.md` and the changelog. Verify with `cd packages/lagrange_host && mix test test/base_packages_test.exs test/host_plays_test.exs`. Verify: the 6 tests of `base_packages_test.exs` pass.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/playbook.ex -- `loop_vars/1` keeps only the first four packages of the merge
  Caught-by: packages/lagrange_host/test/base_packages_test.exs -- "S1: the loop play's extra packages are the kernel's, each registered manifest's and the product's, each once"
  Fault-injection: packages/lagrange_host/lib/lagrange_host/playbook.ex -- `loop_vars/1` also sets `lagrange_base_host_packages: []` as a play var
  Caught-by: packages/lagrange_host/test/base_packages_test.exs -- "S2: a play generated for the loop host never sets the host part"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/base/tasks/base_packages.yml -- the apt task sums the base and extra lists only
  Caught-by: packages/lagrange_host/test/base_packages_test.exs -- "S3: the apt task installs the base list, the play's part and the inventory's part"
