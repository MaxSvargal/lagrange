# SCR-003: the production mode lives under `Lagrange.Verification.Runtime`, and stage 1's counts in `docs/agents/measurements.md`

Status: accepted

Recommended: accept both as implemented on `lane/derive2-1125`; the production mode and its overrides are keys of `config :lagrange_resource, Lagrange.Verification.Runtime`, and task 1.3's `MEASURED` record sits in `docs/agents/measurements.md`, where design.md's "Measured method" already puts every stage's numbers.

## Trigger

Signature: contradiction
Criterion: `verification/FR-005/S3`, task 1.3
Iterations affected: 1 (the 178 lane gate of 2026-11-25 went red on the first form)
Cost to date on this criterion: $0.00

## Current text

Design decision 8:

> The mode is read from `config :lagrange_resource, Lagrange.Verification,
> production: :record | :refuse, overrides: %{subject => mode}`.

Task 1.3:

> record the inventory's counts on Lagrange's fixtures in design.md Context
> as `MEASURED <date>`.

## Why the loop cannot satisfy it

`Lagrange.Verification` is a module of `lagrange_kernel`. A
`lagrange_resource` lib that names it fails the workspace guard
`ops/test/promoted/split_the_framework_into_its_own_repo/package_names_its_dependencies_test.exs`
("packages/lagrange_resource/lib/lagrange/resource/config.ex:
Lagrange.Verification (lagrange_kernel)"), seen on the 178 gate of
2026-11-25. design.md is approved text, so a lane may not write a
`MEASURED` line into its Context.

## Fault layer

Design

## Proposed replacement

Decision 8: "The mode is read from `config :lagrange_resource,
Lagrange.Verification.Runtime`: `mode:` when set (`:production` reads the
production mode, for tests of it), else `:assert` where the package is
compiled for dev or test, else `production: :record | :refuse` and
`overrides: %{subject => mode}` of the same config."

Task 1.3: "... and record the inventory's counts in
`docs/agents/measurements.md` as `MEASURED <date>`."

## Behavior change?

**NO**

The modes and their meaning are as specified; only the config key and the
record's file differ.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [x] design.md (decision 8)
- [x] tasks.md (task 1.3)
- [x] none of specs/, contract.yaml

## Alternatives considered

- A new top-level module `Lagrange.Resource.Verification.Mode` as the key.
  Rejected: `Lagrange.Verification.Runtime` is already the key every test
  and `lagrange_kernel`'s config set (`mode: :assert`), so one key keeps
  one place to look.

## Decision

By: person (accept.sh of lane derive2c-1125)
Date: 2026-11-25
Rationale: option A, as implemented: one config key, and a lane may not write into an approved design.md. Downstream edits applied in the same commit.
