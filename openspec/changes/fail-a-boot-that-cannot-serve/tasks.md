## 1. Rebuild a moved dependency at the start

- [x] 1.1 Copy prebuilt dependencies and builds whole in `Schema.prewarm_command/0`, and delete a merged manifest; verify `sandbox/FR-302/S1`, `sandbox/FR-302/S2`; oracle: a mix project built at 0.7.6 of a git dependency, its lock moved to 0.8.4, with a prebuilt set at 0.8.4, then started.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/schema.ex -- `rm -f "$m"` became `true`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/prewarm_rebuild_test.exs -- "a build already merged with the prebuilt one rebuilds at the start"
  Result: before the change, both scenarios failed with `does not match the requirement ">= 0.8.4 and < 1.0.0-0", got "0.7.6"`. Putting the old `cp -an` merge back ahead of the loop passed all three tests, because the manifest check heals what the merge leaves.
- [x] 1.2 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0.
