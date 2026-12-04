## 1. Hosting

- [x] 1.1 Conclude a merge with no marker left when a proof passes, then record the version; verify `sandbox/FR-346/S1` and `S2`; oracle: a checkpoint that stops at `{:merge_in_progress, _}` fails S1.
  Fault-injection: `ProvenVersion.checkpoint/1` dropped its `{:merge_in_progress, _}` clause.
  Caught-by: `packages/lagrange_hosting/test/lagrange/hosting/proven_version_merge_test.exs` S1 "a passed proof over a resolved merge concludes it and records the version" (1 of 2 failed: the merge was still in progress).

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`.
