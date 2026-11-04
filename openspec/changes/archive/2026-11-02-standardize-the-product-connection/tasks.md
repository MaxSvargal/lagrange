## 1. Prove the shape

- [x] 1.1 Sort Reelsberry's 55 framework keys into D3's three homes, read-only; verify with a table of keys, saved in this change, marking the ones that truly need compile time; oracle: each key names the code that reads it.
- [x] 1.2 On a scratch branch, try the four mechanics everything rests on: a `test --no-start` alias in Reelsberry's umbrella, a stand-in for `Runtime.config/2` loading `Reelsberry.Product` from `runtime.exs` in a built release, and one package's domains moved to its `application/0` `env:`, and one engine port's default declared by model access's `config_keys/0`; verify with a run of each, and `mix ash.codegen --check` for the third; record the verdict in D5, and take D5's fallback if the alias fails.
- [x] 1.3 Do the read-only sort for Axonn: its 192 framework keys into D3's homes and its 95 runtime variables into D2's four groups; verify with the two tables saved in this change; oracle: every `AXONN_DB_*` read is marked platform, tenant or generated-app with a file and line.

## 2. Names and runtime

- [x] 2.1 Add `Lagrange.Product.Names`, `variable:` on `config_keys/0`, the extension rows and the DSL overrides as D2 says; verify `platform/FR-084/S1` and `S2`.
- [x] 2.2 Add `Lagrange.Product.Runtime.config/2`; verify `platform/FR-087/S1` and `S2`; oracle: a built release boots with only the table's variables.
- [x] 2.3 Make the template's roles follow the running suite's repo, and put the role in its fingerprint; verify `testing/FR-921/S1` and `S2`.
- [x] 2.4 Remove `axonn_app` from `TestRepo` and `ops/lib/starter.ex`, and `axonn_test_roles` from `database.ex`; verify `Starter.check/2` passes; oracle: `grep axonn_app packages/*/lib ops/lib` finds only the hosting contract.

## 3. Defaults in packages

- [x] 3.1 Move kernel's defaults into its code, and its 4 `compile_env` reads where D3 allows; verify `mix test` in `lagrange_kernel`.
- [x] 3.2 Move engine's and resource's defaults, and their 8 `compile_env` reads where D3 allows; verify the engine suite passes and the `engine/FR-546/S1` sweep timing holds.
- [x] 3.3 Move storage's and model access's defaults and storage's 2 `compile_env` reads, move package domains to `application/0` `env:`, narrow `Lagrange.Config.ash_domains` to registered extensions, and stop the installer writing defaults; verify `platform/FR-085/S2` and `platform/FR-074/S1`, `S2` and `S3`.
- [x] 3.4 Sort the 29 `compile_env` reads left in web kit, hosting, model access, app and admin kit by D3's rule, and move each one that the compiled code does not depend on; verify `mix test` in each package; oracle: each read that stays has a recorded reason.
- [x] 3.5 Shrink the starter templates to product facts; verify the starter check passes and `platform/FR-085/S1`.

## 4. Entry points

- [x] 4.1 Add `Lagrange.Platform` as a supervisor with `oban_config/2` as a public read and an `oban:` option, reading the DSL's `leaves_out`, and move the starter to it; verify `platform/FR-086/S1` and `S3`; oracle: a test asserts the start and shutdown order matches `children/3`.
- [x] 4.2 Add `Lagrange.Platform.Suite.prepare/2` and the `suite/0` callback, `LagrangeTestKit.start_platform/1` and the `--no-start` finding, and move fakes to options; verify `testing/FR-920/S1`, `S2` and `S3`.
- [x] 4.3 Move the guard and watchdog into `lagrange_test_kit`, and the reaper and sweeper into `lagrange_hosting`, as D9 says, with Axonn's tests for them; verify `testing/FR-922/S1`, `S2` and `S3`; oracle: `grep -i axonn` over the moved code finds nothing.
- [x] 4.4 Move each package suite's helper to the new entry; verify `mix test` over every package.
- [x] 4.5 Remove `boot!/0`, `children/3`, the old `oban_config/2` and `start_platform?`; verify `platform/FR-086/S2`.

## 5. Variables

- [x] 5.1 Rename platform settings to `LAGRANGE_*` in the playbook and doctor, pass the rows to `LagrangeHost.Playbook.derive`, and give the tenant cluster `LAGRANGE_TENANT_DB_*`; verify `deployment/FR-122/S1`, `S2` and `S3`.
- [x] 5.2 Write old and new names for one deploy, and remove `AXONN_*` reads from packages; verify `deployment/FR-123/S1` and `S2`; oracle: `old_names.tsv` holds no window row for a variable, and each other window row left has an owner before 2026-12-31.

## 6. Gates

- [x] 6.1 Add the connection ceiling as a shipped Gatehouse step, and write it and its ceiling file into the starter; verify `platform/FR-089/S1` and `S2`.
- [x] 6.2 Make `mix lagrange.upgrade` exit non-zero on unfinished work; verify `platform/FR-090/S1`; oracle: the `lagrange.exs` case that exited 0 in Reelsberry now fails.
- [x] 6.3 Accept inline contexts in the graph loader and the brief, and write them inline in the starter; verify `platform/FR-091/S1` and `S2`.

## 7. Upgrader and docs

- [x] 7.1 Teach the upgrader to remove default-equal keys, rewrite the `Application`, test helper, `test` alias and runtime call, and report `REASSIGN OWNED`; verify `platform/FR-079/S2`, `S5` and `S7`; oracle: the upgrader run on a copy of Reelsberry at `7074cd7` leaves a passing `mix prepush`, once the product's own `/exports/:token` route, controller and test are gone, which port task 2.2 removes and D11 records.
- [x] 7.2 Rewrite the connection in `packages/lagrange_kernel/README.md`, `usage-rules/extensions.md` and the `lagrange-framework` skill's source, and add the row to `packages/lagrange_kernel/UPGRADING.md`; verify `grep -E 'boot!|start_platform\?' packages/*/README.md packages/*/usage-rules*` finds nothing.
- [x] 7.3 Add each changed package's changelog entry and rewrite its `api.snapshot`; verify `mix gatehouse.api`, `mix openspec.check` and `mix prepush` in Lagrange.
- [x] 7.4 Add the DSL sections of D10 with their upgrader, and remove `product_name` and `tenant_content/0`; verify `platform/FR-102/S1` and `S2`.

## 8. Spike

- [x] 8.1 Try `git:` with `subdir:` for Reelsberry's framework dependencies; verify by `mix deps.get` and `mix compile`; record the verdict in this change's design under D8 and open a separate change if it passes.
