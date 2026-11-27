## Context

Read on `origin/main` with `derive-row-security-from-tenant-isolation` read
from `lane/derive-row-security` (`15c328dd9`).

`LagrangeGen.Resources.Scoped.resource/4` returns the source of one entity's
resource. For scope `organization` it writes `use Ash.Resource` with
`AshPostgres.DataLayer` and `Ash.Policy.Authorizer`, a `multitenancy` block
(`strategy :attribute`, `attribute :organization_id`), read policies on
`<App>.Accounts.Checks.Member` and write policies on
`{<App>.Accounts.Checks.Role, operation: slug}`. `lagrange_resource` is not
among `LagrangeGen.dependencies/0` (`lagrange_app`, `lagrange_gen`,
`lagrange_test_kit`, `gatehouse`), and `lagrange_app` does not depend on it,
though `lagrange_app`'s promoted-surface test already names files that live
in `lagrange_resource` (`Lagrange.Config`, `Lagrange.Env`,
`Lagrange.Owner`).

`ScopedBuildTest` renders plans and asserts on substrings and on
`Code.string_to_quoted/1`; no test compiles a generated resource or reads a
snapshot. `lagrange_gen`'s test dependencies already include `ash_postgres`.

## Goals / Non-Goals

**Goals:** the generated organization resource gets the platform's policy
with no declaration by the person; a test over a generated sample proves it
and fails if the template drops the extension.

**Non-Goals:** the derivation (FR-248); enforcement in a generated
application (needs `lagrange_kernel`'s switch); `tenant_content`.

## Decisions

### D1. `extensions: [Lagrange.Resource]` and `isolated?(:by_check)`

The template adds the option to `use Ash.Resource` and a block after
`multitenancy`:

```
tenant_isolation do
  isolated?(:by_check)
  reason("members and roles are checked by <App>.Accounts.Checks; rows are filtered by organization_id")
end
```

- Alternative: `isolated?(true)`. Rejected: the verifier grades it by a
  recognised tenant comparison in the policies, and the generated policies
  call check modules, which it cannot read.
- Alternative: write the policy in the template with `custom_statements`.
  Rejected: two sources of the policy SQL, and it would diverge from
  FR-248's derivation; the point is to have none.

### D2. The dependency is `lagrange_resource`, listed by the scaffold

`LagrangeGen.dependencies/0` gains
`{:lagrange_resource, path: "vendor/lagrange_resource"}`, in the form of the
`lagrange_app` entry. The vendored copy follows whatever copies
`lagrange_app` today (`lagrange_gen.new`, `lagrange_gen.upgrade`,
`fetch_locked`).

- Alternative: `lagrange_app` depends on `lagrange_resource`. Rejected:
  `lagrange_app` is the runtime library for every generated application,
  including visitor and account-only ones that need no extension, and would
  carry AshPostgres and its transformers for them.
- Alternative: a thin `LagrangeApp` module re-exporting the extension.
  Rejected: Spark extensions are named by module and compiled by their
  transformers; a wrapper duplicates the DSL.

`platform/FR-014` says `lagrange_app` holds every SDK module generated code
names. `Lagrange.Resource` is the one exception this change creates, and
this change MODIFIES FR-014 to name it: the extension stays in
`lagrange_resource`, which the generated application lists (SCR-001).

### D3. The sample is rendered, compiled and migrated in the test

`scoped_isolation_test.exs` renders an organization plan with
`Plan.render(plan, app: "tasks")` (as `ScopedBuildTest` does), compiles the
generated domain, repo and resource with `Code.compile_string/1` under a
unique module namespace, then calls
`AshPostgres.MigrationGenerator.generate/2` with `snapshot_path` and
`migration_path` in a `tmp_dir`, and reads the snapshot JSON and the
migration. Generation needs no database. A fault test swaps the rendered
source (removing the extension) and asserts the snapshot lacks the
statement.

The generated resource's other collaborators (`Tasks.Accounts.Checks.*`,
`Tasks.Accounts.User`) are compiled as stubs in the test, because the
policies and relationships name them.

### D4. Goldens are regenerated

The organization goldens (`organizations.golden`,
`subscriptions_organizations.golden`) change by the extension line and the
block; they are regenerated, not edited, and the diff is the extension and
block only.

## Enforcement

- The sample test (S2, S3) fails when the template drops the extension.
- `LagrangeGen.dependencies/0` is read by the dependency test (FR-251/S1).
- The goldens pin the rendered text.

## Risks / Trade-offs

- [A generated application gains `lagrange_resource` and its Ash transformers
  at compile time] -> small; it is the library every platform resource uses.
- [Policy created but not enforced in a generated application] -> inert by
  design; the proposal's Non-Goals names it.
- [FR-248 not merged or changed in review] -> `depends_on` holds the start;
  the sample test would fail on a base without it, which is the signal.

## Migration Plan

Applications regenerate with `mix lagrange_gen.upgrade`, run
`mix ash.codegen`, and migrate. Rollback: the generated migration's `down`
drops the policy.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Lagrange.Resource` and FR-248's transformer | Reused: the template only names the extension. |
| `LagrangeGen.Resources.Scoped` | Extended. |
| `ScopedBuildTest` helpers (`plan/2`, `render/1`) | Reused by copying the plan shape into the new test file, since they are private. |
| `AshPostgres.MigrationGenerator` | Reused as the snapshot oracle, as `mix ash.codegen` does. |
| `LagrangeGen.dependencies/0` | Extended by one entry. |
| `compile-every-generated-app-without-warnings` (FR-233) | Not reused: it compiles a whole application in `lagrange_ops`; this proves one resource's snapshot inside `lagrange_gen`. Its fixture plans may later cover the new block. |
