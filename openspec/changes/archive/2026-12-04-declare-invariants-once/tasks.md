## 1. Declaration

- [x] 1.1 Add the `Lagrange.Resource.Invariants` extension: an `invariants` section with one `invariant` entity (`on`, `holds`, `after`, `keys`, `enforce`, `explain`, `scan`), and a verifier that names the invariant and the field or action when `holds` reads a field `on` lacks or `after` names an action the resource lacks; verify `platform/FR-127/S3`; oracle: a verifier that checks `after` but not the fields `holds` references lets `credit_left` compile.
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/invariants/verifiers/declarations.ex -- rows/3 answered no problem instead of checking the fields `holds` references
  Caught-by: packages/lagrange_resource/test/lagrange/resource/invariants_test.exs:27 -- "a field `on` does not have does not compile"

## 2. Transaction path

- [x] 2.1 Add the transformer that attaches one after-action change to each action in `after`, on the non-atomic and the atomic path, reading the touched keys of `on` (the action's own record without `keys`) in one query filtered to `not holds`, and returning an `Ash.Error.Invalid` with the explained text under `:refuse`; verify `platform/FR-127/S1` and `S2`; oracle: reading every row of `on` instead of the touched keys refuses S2's draw.
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/invariants/rows.ex -- read/3 read every row of `on` instead of the touched keys
  Caught-by: packages/lagrange_resource/test/lagrange/resource/invariants_test.exs:134 -- "draw beside a row already broken succeeds"
- [x] 2.2 Resolve `enforce` per check (an atom, or a `{Module, :fun}` called with the tenant and the invariant), read nothing under `:off`, and under `:report` hand one issue per broken row (invariant, row key, the values `holds` read, action, actor) to the sink after the transaction; add the `Lagrange.Resource.Invariants.Sink` behaviour named by `config :lagrange_resource, Lagrange.Resource.Invariants, sink:` and read through `Lagrange.Config`; verify `platform/FR-128/S1`; oracle: resolving `enforce` once at compile time gives tenant A and tenant B the same answer.
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/invariants/invariant.ex -- enforcement/2 kept the first answer of the `enforce` callback for every tenant
  Caught-by: packages/lagrange_resource/test/lagrange/resource/invariants_enforcement_test.exs:24 -- "one tenant's breaking draw commits with an issue, another's is refused with none"
- [x] 2.3 Add an `invariant_sink` check to `Lagrange.Platform.Application`'s boot checks over the resources of `Lagrange.Config.ash_domains()`, failing naming each invariant that can report while no sink is configured; verify `platform/FR-128/S2`; oracle: a check that answers `{:warn, _}` instead of `{:error, _}` lets S2's boot go on.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_application.ex -- missing_sink/0 answered {:warn, _} instead of {:error, _}
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/invariant_sink_boot_check_test.exs:20 -- "a reporting invariant without a sink stops the boot naming it"

## 3. Reconciliation

- [x] 3.1 Add the reconciliation for one resource and tenant: every row of `on` filtered to `not holds`, plus the `scan` module's `violations(invariant, tenant, :all)`, each issue keyed by invariant and row key, skipping an invariant that resolves to `:off`; verify `platform/FR-219/S1`; oracle: keying an issue by the read's position instead of its row key hands S1's second run a different key.
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/invariants/reconcile.ex -- reconcile/2 keyed an issue by the read's position instead of its row key
  Caught-by: packages/lagrange_resource/test/lagrange/resource/invariants_reconcile_test.exs:16 -- "a row broken by a direct write is named, and a second run hands the same key again"
- [x] 3.2 Add the reconciliation worker to `lagrange_kernel` on the `:maintenance` queue with a row in `Lagrange.Platform.Kernel.crontab/0`, one pass per tenant over every resource declaring an invariant; verify a case added to `test/lagrange/platform/maintenance_queue_test.exs` in `lagrange_kernel`; oracle: a worker declared on `:tenant_work` fails the queue assertion.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_invariant_reconciler.ex -- the worker declared queue: :tenant_work
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/maintenance_queue_test.exs:106 -- "the invariant reconciliation runs on maintenance, one pass per tenant"

## 4. Derived test

- [x] 4.1 Add the invariants kit `Lagrange.Resource.Test.Invariants` beside `Lagrange.Resource.Test.Transitions` in `lagrange_resource`'s test support: per invariant, a `stream_data` property over generated sequences of its `after` actions asserting that the keyed check refuses or reports exactly when a full scan of `on` finds a broken touched row, that a refused step wrote no row, and that a reporting step returned no error; verify `testing/FR-1050/S1`; oracle: a kit that compares the keyed check with itself passes S1's fixture whose change a test transformer strips.
  Fault-injection: packages/lagrange_resource/test/support/lagrange/resource/test/invariants.ex -- step/5 took the keyed check's own answer as the scan's verdict
  Caught-by: packages/lagrange_resource/test/lagrange/resource/invariants_kit_test.exs:28 -- "a resource that lost its check fails naming the invariant"

## 5. Gates

- [x] 5.1 Run `mix precommit` and `openspec validate declare-invariants-once --strict`. {no-behavior: gate runs; no logic}
  Gate: `lagrange-lane-gate lagrange precommit` green on 178 at tree 6658ef3901cd, 2026-11-24; `openspec validate declare-invariants-once --strict` exits 0.
