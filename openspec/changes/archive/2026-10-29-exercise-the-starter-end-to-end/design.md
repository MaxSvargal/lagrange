## Decisions

- **Generate, don't commit.** The starter is the installer's output, so the
  reference cannot drift from what a new product gets.
- **Prepush, scoped.** The step is minutes long; `affected` runs it only
  for diffs under the packages it uses.

## Reuse record

- `Ops.Starter`, the installers, the doctor, `lagrange.host.playbook`, `host.converge --dry-run`.

## Enforcement

The gate step itself, keyed `platform/FR-076/S1`.
