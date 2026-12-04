## Why

`LagrangeHost.Playbook` writes a product's host files (`site.yml`,
`group_vars/all/allocation.yml`, `group_vars/all/extensions.yml` and the
rest), and the product's own `ansible-lint` then judges them. Lagrange
lints only its hand-written roles (`ops/scripts/ansible-lint.sh` walks
`packages/*/priv/ansible`), never what its generator writes. So a
generator fault is found in a product: on 2026-12-04 `yaml_scalar/1`
(`packages/lagrange_host/lib/lagrange_host/playbook.ex:215`) wrote JSON
flow sequences into Axonn's `allocation.yml`, and Axonn's lint failed
`yaml[commas]` (`## Evidence`). Axonn already excludes the generated
`extensions.yml` from its lint to get past the same kind of finding.

## What Changes

- **Lagrange's gate lints every host file the generator writes for a
  fixture product (`deployment/FR-1945`).** A lagrange_host test renders
  the full host tree of a fixture product that has tenants, extensions,
  a loop and its own roles, through `LagrangeHost.Playbook.derive/7`, into
  a temporary directory, and runs `ansible-lint` over it at the
  production profile with the platform's `.ansible-lint`, excluding no
  generated file. A finding fails the test naming the generated file, the
  rule and the line. The `ansible_lint` gate step runs that test.

## Non-Goals

- Fixing `yaml_scalar/1`: the hotfix lane `hotfix/copies-fp-1204` does
  that; this change keeps the next one from reaching a product.
- A product's own roles and their lint: `mix host.lint`
  (`deployment/FR-281`).
- Converging the rendered tree: `converge-the-generated-site-beside-a-guest`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1945`.

## Consumers

- `packages/lagrange_host/lib/lagrange_host/playbook.ex`, whose output
  the new test lints.
- Axonn and Reelsberry, whose generated host files their own
  `ansible-lint` judges after each pin raise.

Cost: one ansible-lint run over a fixture tree in the `ansible_lint`
step, a few seconds beside the roles' lint.
Escape hatch: a rule the platform config skips is skipped here too; a
product's stricter rule stays the product's own.

## Impact

- `packages/lagrange_host/test/fixtures/site_cohost`: tenants, an
  extension and loop variables so every generated file is written.
- `packages/lagrange_host/test/generated_host_lint_test.exs`: new.
- `ops/lib/gates.ex`: the `ansible_lint` step runs the test.

## Metric

`generated_host_file_lint_findings_in_products`: lint findings in a
product's generated host files after a pin raise, and generated files a
product's `.ansible-lint` excludes. One finding and one exclusion on
2026-12-04 (Axonn); target 0.

## Evidence

Dated 2026-12-04, read on Lagrange dad52d639b and Axonn `main`.

| What | Where |
|---|---|
| Lists and scalars written as JSON | `packages/lagrange_host/lib/lagrange_host/playbook.ex:215` to `:218` (`yaml_scalar/1`, `JSON.encode!/1`) |
| Axonn's lint fails on it | `ops/ansible/group_vars/all/allocation.yml` (`domains: ["axonn.io"]`), `yaml[commas]` |
| Axonn excludes a generated file | Axonn `ops/ansible/.ansible-lint`, `group_vars/all/extensions.yml` |
| Lagrange lints roles only | `ops/scripts/ansible-lint.sh` (each `packages/*/priv/ansible`) |
| The fix in flight | lane `hotfix/copies-fp-1204` |
