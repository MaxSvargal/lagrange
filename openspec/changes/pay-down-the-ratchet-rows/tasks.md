## 1. Tools

- [x] 1.1 Write the `--write` tests first on a fixture tree: S3 and S4 are red on `main`, where the row falls to 7400. Then pass sizes rounded up to the next 1000 from `SpecBytes.write/1` to `DocRules.lower_bytes/2`. Verify `verification/FR-071/S1` to `S4`. Oracle: rounding inside `DocRules.lower_bytes/2` passes S3 and S4 but also loosens the agent docs' rows, so a test of `mix docs.rules --write` must keep lowering a doc's row to its exact size.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_bytes.ex -- `write/1` passed the exact sizes, not `round_up/1` of them
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/spec_bytes_test.exs:45 -- "--write lowers the shrunk spec's row to its rounded size and leaves the grown one's"
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules.ex -- `lower_bytes/2` rounded each size up to the next 1000
  Caught-by: packages/gatehouse/test/gatehouse/doc_rules_test.exs:154 -- "--write lowers rows and the ceiling and never raises them"
- [x] 1.2 Write the fixture-namespace tests first. S1 is red on `main`, where `fixture-x` counts. Then skip `fixture-*` ids under `test/` in the cited-ids count, and fail them elsewhere. Verify `verification/FR-1030/S1` and `S2`. Oracle: skipping `fixture-*` everywhere passes S1 and fails S2.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/cited_ids.ex -- `stray_fixtures/1` found nothing, so `fixture-*` ids were skipped everywhere
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/cited_ids_test.exs -- "a fixture id in library code fails naming the file and the id"

## 2. Cited ids

- [x] 2.1 Rename the fixture ids in tests to `fixture-*`: namespaces `x`, `cap`, `ghost`, `nrouting`, `nshop`, `nbilling`, `tbilling`, and the `orders` ids raised for the dialect tests' fixtures (commit 26028c13). Lower their rows with `mix gatehouse.openspec.cited --write`. Verify that the check passes and that each renamed namespace's row is 0. Oracle: renaming an id that a test uses to grade a real scenario breaks that test's key, so the package suites must stay green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/cited_ids.ex -- `citation/1` read the match without dropping its leading `\n` or `\t` escape
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/cited_ids_test.exs -- "an id after a \\n or \\t escape is read without the escape's letter"
  Rows: x, cap, ghost, nrouting, nshop, nbilling, tbilling, orders, shop, kernel, platform, verification and studio-design fell to 0; studio 96 to 47, routing 107 to 18, design 20 to 15, deployment 41 to 40, testing 3 to 2, agents 703 to 699 (design D5, D6).
- [x] 2.2 Pay down the `agents` row (703) by design D3, one package per session, starting with `packages/lagrange_engine`. Lower the row after each package. Verify that the row falls by the count paid and that `mix openspec.check` passes. Oracle: re-citing to any living id passes the count, so each re-cite names the requirement whose text describes the cited line, and a reviewer can check it from the diff.
  Rows: agents 699 to 689: four re-cites to `engine/FR-435`, two to `engine/FR-428`, one to `engine/FR-450`, three citations dropped (design D7).
  Adoption: the other 689 citations need their requirements adopted under the same ids; design D7 lists them by axonn spec for a draft outside this change.
- [ ] 2.3 Pay down `sandbox` (119), `routing` (107) and `studio` (96, with `studio-design`) by design D3, one namespace per session. Lower each row. Verify each row is 0 and `mix openspec.check` passes. Oracle: as in 2.2. {tier: standard}
  Deferred: paused by the orchestrator; the studio and studio-design ids move when split-the-core-from-the-agent-studio lands (studio-design is already 0 after 2.1).
  Blocked: rechecked 2026-11-06 (design D10). `routing` (18) and `sandbox` (119) cite ids of `lagrange_hosting` modules that `specify-the-core-before-more-tooling` lists in `residue/hosting.md`; no living `hosting` or `hosting-routing` requirement states their lines, so each waits for its residue group's change. `studio` (47) waits for `split-the-core-from-the-agent-studio`, still open.
- [ ] 2.4 Pay down `deployment` (41), `design` (20), `shop` (9), `api` (8), `assets` (7), `agents-runs`, `kernel`, `testing`, `verification` and `platform` by design D3. Lower each row. Verify each row is 0 and `mix openspec.check` passes. Oracle: as in 2.2. Dropping a citation from a moduledoc that is the only place a behaviour is named loses it, so such a case is adopted instead.
  Rows: agents-runs 3 to 0 by naming its three ids `agents/FR-090`, `FR-091` and `FR-095` (agents 689 to 692); shop, kernel, verification and platform were already 0 after 2.1 (design D8).
  Deferred: deployment (40), design (15), api (8), assets (7) and testing (2) have no living requirement to re-cite to; they wait for the adoption drafts design D8 lists.

## 3. Compile-connected edges

- [x] 3.1 Cut or record the kernel's seven new edges (`ActorPersister -> User`, five resources `-> Checks.ProductAllows`, `Outbox -> Outbox.SignalReceipt`) by design D4, and the gen edge `LagrangeGen.Accounts.Igniter -> LagrangeGen.Plan`. Verify that `mix gatehouse.compile_connected` reports neither package. Oracle: re-recording every edge without trying to cut it empties the report too, so each kept row names the DSL that forces it.
  Cut: `ActorPersister -> User` (`@resource` is the name written out, not `inspect(User)` called in the module body) and `LagrangeGen.Accounts.Igniter -> LagrangeGen.Plan` (`@files` became `files/0`). Kept with a comment naming the DSL: the five `-> Checks.ProductAllows` rows (an Ash `policies` check; the check calls `Accounts.Authority`) and `Outbox -> Outbox.SignalReceipt` (an Ash domain's `resources`, as `Outbox -> Outbox.Run` already is). `mix gatehouse.compile_connected` reports neither package.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/actor_persister.ex -- `@resource` written as "Lagrange.Accounts.Users"
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/actor_persister_test.exs:17 -- "a member's stored reference reloads the user"
  After merging main: the new BoundSession resource added `Accounts -> BoundSession` (domain `resources`) and `BoundSession -> Checks.ProductAllows` (a `policies` check); both are recorded with the same comments, and the report again names no kernel row.
- [x] 3.2 Cut or record web_kit's eleven new edges (`-> Shell.Router`, `-> LagrangeWeb`) by design D4. Verify that `mix gatehouse.compile_connected` reports no web_kit row. Oracle: as in 3.1.
  Deferred: paused by the orchestrator; the web_kit shell edges move when split-the-core-from-the-agent-studio lands.
  After merging main the report is 51 > 38: main added `Live.SessionHook <-> Shell.Hooks`, two edges more than the eleven this task names.
  Cut: the ten edges a `facade:` alias in a moduledoc made (eight modules `-> Shell.Router`, `Shell.Router.Screens -> Shell.Router`, `Live.SessionHook -> Shell.Hooks`); the facade is now a string, which `Gatehouse.Graph.References.facades/1` reads as the same module (design D10). Kept with a comment naming the DSL: `ExportController` and `ExportHTML -> LagrangeWeb` (`use LagrangeWeb, :controller` and `:html`) and `Shell.Hooks -> Live.SessionHook` (the `@stages` attribute). Main's kernel edge `Accounts.User -> Accounts.Locale` (an Ash attribute type) is kept the same way. `mix gatehouse.compile_connected` reports neither web_kit nor kernel (2026-11-06).
  Fault-injection: packages/gatehouse/lib/gatehouse/graph/references.ex -- a string `facade:` read as `nil`
  Caught-by: packages/gatehouse/test/gatehouse/graph/references_facade_test.exs -- "a facade written as a string names the same module as one written as an alias"
- [x] 3.3 After `split-the-flow-runtime-from-agent-words` archives, cut or record the engine's seven new edges (`-> RoleOptions`, `-> ProcessDefaults`) by design D4. Verify that `mix gatehouse.compile_connected` reports no engine row. Oracle: as in 3.1.
  Deferred: waits for split-flow archive (`split-the-flow-runtime-from-agent-words` is still open on main; `mix gatehouse.compile_connected` reports lagrange_engine 106 > 99).
  Unblocked: the split archived on 2026-11-06. On 2026-12-03 the engine's xref graph (Dec 2 manifests) held 109 edges against 99 rows: the six `-> RoleOptions`, `Flow.Dsl.Extension -> ProcessDefaults`, and three from main (`Engine -> FlowSettings`, `FlowSettings -> Checks.FlowPolicy`, `Run.Lifecycle -> Flow.LeftWork`).
  Cut: the six `-> RoleOptions` edges. `RoleOptions.all/0`'s default readers name their modules as strings, turned into modules when read, so `RoleOptions` depends on no engine file and its compile-time users no longer recompile with the readers (design D11). Kept with a comment naming the DSL: `Flow.Dsl.Extension -> ProcessDefaults` (`transformers:`), `Engine -> FlowSettings` (`resources`), `FlowSettings -> Checks.FlowPolicy` (`policies`) and `Run.Lifecycle -> Flow.LeftWork` (a generic action's `run`, `actions`).
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/role_options.ex -- the `subjects` reader written as "Lagrange.Engine.Pipeline"
  Caught-by: packages/lagrange_engine/test/lagrange/engine/role_options_test.exs:23 -- "each listed reader reads its option"
  Not run (lane in no-check mode): `mix gatehouse.compile_connected` and the engine suite; the orchestrator's gate run verifies both.

## 4. Agent docs

- [x] 4.1 Bring `codemap.md`, `conventions.md`, `gates.md`, `testing-fixtures.md`, `testing-practices.md`, `testing.md`, `testing-evidence.md` and `testing-tiers.md` under their rows in `docs/agents/bytes.ceiling`. Cut restated rules and move long forms behind a pointer. Verify that `mix docs.rules` reports none of them. Oracle: raising a row with `--reset` empties the report without cutting a byte, so the rows must not rise in the diff.
  Deferred: paused by the orchestrator; tighten-ratchets-and-produce-derived-files may take the codemap.md and gates.md tables out of git.
  Done by `bring-the-agent-docs-under-their-ceilings` on main: `mix docs.rules` on 2026-11-06 reports no doc over its row, and no row rose. {no-behavior: doc text only; the check's own output is the evidence}

## 5. Gates

- [x] 5.1 Run `mix precommit` and `openspec validate pay-down-the-ratchet-rows --strict`.
  After `git merge main`: `mix precommit` exit 0, `mix openspec.check` exit 0, `openspec validate pay-down-the-ratchet-rows --strict` valid. Suites: kernel 926, engine 739, admin_kit 187, gen 199 (1 skipped), gatehouse_openspec 236 passed. The merge needed `scenario_links_test.exs` to remove `fixture-routing` (renamed in 2.1) and eight compile-connected rows to take main's owner tail (design D9).
