## 1. Keys

- [x] 1.1 Write testing/FR-1501/S1 and S2 first in
  `packages/gatehouse/test/gatehouse/tests/dependency_key_test.exs`, then
  replace the root lock in the keys with the dependency file hashes and Hex
  entries, and map templates to their module `{tokens: 60000}`
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/dependency_key_test.exs` 6 passed; 0/6 on the base (every test unpassed, cause the root `mix.lock` in every key). Neighbours green: lock_selection, closure, closure_mode, closure_triggers, affected, affected_since_base, settings, node_key, repeat, reach, reach_replay, risk_order, durations, recorded_suites, first_red, mutation, gates_since (`closure_test` and `reach_test` now expect no `mix.lock` in a closure).
  Fault-injection: the root `mix.lock` put back in every key (`Closure.build/2` globals); separately, no template claimed by any `.ex` file (`Locks.owners/2` empty)
  Caught-by: testing/FR-1501/S1, testing/FR-1501/S2 and the Hex and unreadable-revision cases (all 6 red); template fault: testing/FR-1501/S2 (both cases red)
  Decision: a dependency file's hash is its git blob at the locked revision (`git ls-tree` in `deps/NAME`); its modules are parsed from the checkout when its bytes are that blob, else from `git show`, cached by blob beside the scan cache (`<cache>.deps`).
  Decision: a template belongs to the `.ex` file of its directory with its first name segment (`a.html.heex` to `a.ex`), to each `.ex` file whose `embed_templates` matches it or whose string literal names it; an unclaimed template counts for every `.ex` file of its directory, else of its dependency.
  Decision: a git entry whose revision `deps/NAME` cannot show, and every Hex entry, keys its lock entry into the apps that reach it; an unreadable lock keys its bytes into every test. A product listing `mix.lock` in `globals:` no longer puts it in the keys.
  Decision: only modules the closure names directly count; a dependency module reached only through another dependency module, and non-`.ex` dependency files such as `priv/` migrations, move no key.

## 2. Templates and gates

- [x] 2.1 Drop `mix.lock` from the `globals:` of the three templates; run
  `mix precommit` and `mix openspec.check` `{tokens: 15000}`
  Verify: `globals:` without `mix.lock` in `mix gatehouse.install`, `lagrange_gen/priv/base/.gatehouse.exs`, `lagrange_kernel/priv/templates/starter/.gatehouse.exs`, the README example and the ten goldens that print them; `gatehouse_install_test` 12 passed, `lagrange_gen` `templates_test` 6 passed, `lagrange_kernel` `platform_starter_output_test` 2 passed; `mix precommit` exit 0 (warnings only, none new: `Closure.source_scans/2` is `@doc false`, `node_keys/4` kept under 40 lines); `mix openspec.check` exit 0; `openspec validate key-a-test-on-the-dependency-files-it-loads --strict` valid.
