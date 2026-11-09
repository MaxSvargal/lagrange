# SCR-001: FR-228 covers suite and tooling reads that no product runtime declares

Status: accepted

Recommended: scope FR-228 to the runtime packages' `lib` calls, outside `lib/mix/` and `quote`, with suite and tooling switches listed by name

## Trigger

Signature: contradiction
Criterion: platform/FR-228/S2, task 4.3 oracle
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> Every environment variable a framework package reads SHALL be declared by an extension's `config_keys`.

> Oracle: deleting the hosting password row fails S2.

## Why the loop cannot satisfy it

Read literally, "every framework package" includes the tooling packages
(gatehouse, lagrange_gen, lagrange_host, lagrange_loop, lagrange_test_kit)
and the suite and upgrade code inside the kernel. Those read
`LAGRANGE_PATH`, `LAGRANGE_DB_*`, `LAGRANGE_TEST_DB_*`,
`LAGRANGE_INTEGRATION_CLI` and the test kit's switches while a developer
or a suite runs, never in a product release. A `config_keys` row sets a
product's app env at boot, so declaring them would make
`Lagrange.Product.Names.variables/1` list suite switches as host
variables, and the host playbook would write them.

The source also holds `LAGRANGE_*` reads inside generated-code text
(`MaterializedApp`, the starter, the upgrader's `quote`s). Those run in
another program, not the package.

The oracle cannot fail: no package reads `LAGRANGE_SANDBOX_DB_PASSWORD`.
`Lagrange.Hosting.DataStore` takes the password from
`config :lagrange_hosting, :sandbox_database`. The row exists so a
product can delete its own hand read. Deleting it leaves no undeclared
read.

## Fault layer

Contract

S2's guard and the task's oracle assume reads that do not exist, and the
requirement's scope takes in programs the requirement is not about.

## Proposed replacement

> Every `LAGRANGE_*` environment variable that the kernel or a package contributing `lagrange_extensions` reads through `System.get_env/fetch_env` or `Lagrange.Env.get/fetch`, in `lib` outside `lib/mix/` and outside a `quote`, SHALL be declared by an extension's `config_keys` row, except the suite and tooling switches the guard names: `LAGRANGE_PATH`, `LAGRANGE_DB_HOST`, `LAGRANGE_DB_PORT`, `LAGRANGE_INTEGRATION_CLI` and `LAGRANGE_TEST_DB_*`.

> Oracle: deleting hosting's `LAGRANGE_SANDBOX_TOOLCHAIN` row fails S2, naming `sandbox_settings.ex:77`.

## Behavior change?

**NO**

The rows, the guard's scenario (an undeclared `LAGRANGE_NEW_THING` read is
named with its file and line) and every product release are the same under
both wordings. Only which source files the guard reads changes. No product
reads or config change.

## Blast radius

contained
Capabilities affected: platform

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/platform/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for platform/FR-228/S2

## Alternatives considered

- Declaring the suite and tooling variables as rows whose parse returns
  nil. Rejected: `Names.variables/1` would hand them to the host playbook
  as production variables.
- Moving every tooling read to `Lagrange.Config`. Rejected: they run
  before or outside a product's config, in mix tasks and the suite's
  bootstrap.

## Decision

By: orchestrator, standing permission 1 (~/.claude/standing-permissions.md)
Date: 2026-11-09
Rationale: narrows the text to the reads the guard and releases already cover; no row, read or release changes.
