## 1. Settings section

- [x] 1.1 Add the `settings` section with `setting` (an Ash type and a default), `choice` (allowed values and a default) and `policy`, and a `Check` error naming the flow and the choice when a choice has no default; verify with a compile test of a choice without a default; oracle: marking `default` `required: true` in the entity schema fails with Spark's message, which does not name the choice's flow.
  Fault-injection: the `choice` entity's `default` marked `required: true`.
  Caught-by: `test/lagrange/engine/flow/settings_section_test.exs` "a choice without a default refuses the build, naming the flow and the choice" (1 of 3 failed: Spark's message names the module and the path but not `choice :route` or its values).

## 2. Tenant rows

- [x] 2.1 Add `Lagrange.Engine.FlowSettings` with `tenant_id` multitenancy, `flow`, `values`, `version`, `author_id`, the `(tenant_id, flow, version)` identity, `:current` and `:history`, and its migration; verify with `mix ash.codegen --check`.
  Verified: `mix ash.codegen --check` on `Lagrange.Engine` exits 0 with `20261105090732_flow_settings`; its unique index is `(tenant_id, flow, version)`.
- [x] 2.2 Add `:write`, running `Profiles.Changes.Version` keyed on `flow`, casting `values` through the flow's schema and authorizing through the flow's `policy` check; verify `engine/FR-552/S1`; oracle: keying the version on `flow` without the tenant gives S1's company A version 2 when company B wrote first.
  Fault-injection: `Profiles.Changes.Version` numbered with its query bypassing multitenancy (`multitenancy: :bypass_all`), so the newest version is read across tenants.
  Caught-by: `test/lagrange/engine/flow/tenant_settings_test.exs` S1 "a company sets a two-level approval over a threshold" (1 of 2 failed: company A's row was version 2 after company C wrote first).
- [x] 2.3 Refuse an unknown key, a wrong type and a value outside a choice with one field error per key; verify `engine/FR-552/S2`; oracle: dropping unknown keys silently stores S2's row as a new version without `treshold`.
  Fault-injection: `Flow.Settings.cast/2` dropped an unknown key instead of answering an error for it.
  Caught-by: `test/lagrange/engine/flow/tenant_settings_test.exs` S2 "an unknown key is refused by name" (1 of 4 failed: the write returned `{:ok, row}`, a new version without `treshold`).

## 3. Pinning

- [x] 3.1 Add `settings` and `settings_version` to `Run` with a change on `:admit_flow` that resolves `code default < tenant row`, and its migration; verify `engine/FR-553/S1`; oracle: reading the current row when the branch runs sends S1's paused run to `:two_level`.
  Fault-injection: the runner built the step context from `Flow.Settings.resolve/2`, the tenant's current row, instead of the run's pinned `settings`.
  Caught-by: `test/lagrange/engine/flow/pinned_settings_test.exs` S1 "an edit mid-run changes only new runs" (1 of 2 failed: the paused run took `[:drafting, :two_level]`).
- [x] 3.2 Add `settings` to `Flow.Context`, cast through the schema when the runner builds it, and return `settings` and `settings_version` from `Flow.status/2`; verify `engine/FR-553/S2`; oracle: answering the current row's version instead of the pinned one reports a later version for S2's run after a write.
  Fault-injection: `Flow.status/2` answered the version of the tenant's current row (`Flow.Settings.resolve/2`) instead of the run's `settings_version`.
  Caught-by: `test/lagrange/engine/flow/pinned_settings_test.exs` S2 "the run shows which settings it ran with" (1 of 3 failed: version 4 instead of 3).
  Note: `Flow.Context.settings` landed with 3.1 (design.md, Settled while building).

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate configure-flows-as-rows-over-coded-steps --strict`.
  Verified: after merging main, the engine suite passes 762 of 762, `mix precommit` exits 0, `mix ash.codegen --check` on `Lagrange.Engine` exits 0, and the strict validation reports the change valid.
