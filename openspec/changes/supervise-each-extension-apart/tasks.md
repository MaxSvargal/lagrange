## 1. Bulkheads

- [x] 1.1 Add `Lagrange.Platform.Bulkhead` and have `Lagrange.Platform.tree/3` start each extension's children under it. Verify: `mix test test/lagrange/platform/bulkhead_test.exs` in `packages/lagrange_kernel` grades platform/FR-339/S1, S2 and S3. Oracle: with the flat tree a crash loop stops the platform's supervisor. {tokens: 60000}
  - Decided 2026-11-24: `Lagrange.Platform.Application.children/1` gathers each extension's children eagerly, so a raise still comes from `tree/3`, and the child specs are made once, in `Bulkhead.child_spec/1`.
  - Decided 2026-11-24: a bulkhead answers `which_children` with its supervisor, and any other call with `{:error, :badcall}`, so a walker of the tree cannot end it.
  Decided 2026-11-26: the extension's supervisor is unnamed and `which_children` names it by the extension, so no atom is made at run time (source rule `no_runtime_atoms`); nothing looked it up by name.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_bulkhead.ex -- the `:EXIT` of the supervisor became `{:stop, reason, state}` instead of a later start
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/bulkhead_test.exs -- "the children of a supervisor that gave up run again, and the log names the extension"
  Result: bulkhead_test and heap_bound_test 12 passed; with the fault 5/8.
- [x] 1.2 Update the tests that read the flat tree: `packages/lagrange_engine/test/lagrange/engine/platform_entry_test.exs`, `packages/lagrange_hosting/test/lagrange/hosting/extension_test.exs`, `packages/lagrange_model_access/test/lagrange/model_access/boot_check_test.exs`, `extension_contract_test.exs` there and `test/promoted/move_release_and_operator_tasks_to_the_platform/boot_list_test.exs`. Verify: each passes, and the platform's children they find are the ones they found before. {tokens: 30000}
  - Decided 2026-11-24: `Bulkhead.children/1` returns any other spec of the tree as a list of itself, so a test flattens the tree with one call.
  Fault-injection: none; the task changes tests only, to flatten the tree with `Bulkhead.children/1`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/platform_entry_test.exs, packages/lagrange_hosting/test/lagrange/hosting/extension_test.exs and the three model_access files -- each passed on the merge with main
  Result: engine 8 passed, hosting 13 passed, model_access 27 passed, on the merge with main.
- [x] 1.3 Set the VM heap bound in `Lagrange.Platform.init/1` with the `max_heap_mb:` config key. Verify: `mix test test/lagrange/platform/heap_bound_test.exs` in `packages/lagrange_kernel` grades platform/FR-339/S4. Oracle: without the flag the process grows past the bound and lives. {tokens: 20000}
  - Decided 2026-11-24: a tighter bound the VM already holds stays, since `Gatehouse.Ceiling` sets one in a test VM and `+hmax` is the host's.
  - Decided 2026-11-24: the default is in `Lagrange.Platform.Config.max_heap_mb/0`, not in the key's schema, which an installer would write into a product's config.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform.ex -- `bound_heaps/0` set no flag, `if false and words > 0 ...`
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/heap_bound_test.exs -- "a process past the bound is ended and logged, and another takes its place"
  Result: 4 passed; with the fault 2/4.
- [x] 1.4 Name both in `packages/lagrange_kernel/CHANGELOG.md`. Verify: the entry names platform/FR-339. {no-behavior: docs}

## 2. Gates

- [x] 2.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs}
  Result: `MIX_ENV=test mix openspec.check` exit 0 on the lane at 2026-11-26; none of its warnings names this change, and `mix gatehouse.openspec.ids` reports 0 collisions.
