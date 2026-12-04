## Why

`mix fix` cannot repair a lagging skill in a product. The `:usage_rules`
step's fix is `mix usage_rules.sync --yes`
(`packages/gatehouse/lib/gatehouse/steps.ex:365`), and `mix gatehouse.fix`
runs every fix with `MIX_ENV` set to the gate's environment
(`packages/gatehouse/lib/gatehouse/gates.ex`, `fixed?/3`). In a product
whose `precommit` prefers `test`, that is `test`. `usage_rules` is a
dev-only dependency, so the task is not found and `mix fix` exits non-zero.
Axonn's pin bump of 2026-11-23 hit it; the repair was typing
`MIX_ENV=dev mix usage_rules.sync --yes` by hand (design.md, `## Evidence`).

The 2026-11-03 change `hold-product-skills-to-their-usage-rules` kept the
plain text on purpose, so that the named command reads like what a person
types. It did not account for `mix gatehouse.fix` setting the environment
itself, so the plain text never works through `mix fix`.

## What Changes

- The `:usage_rules` step's fix becomes `MIX_ENV=dev mix usage_rules.sync --yes`.
  It runs through `mix fix` and works when a person pastes it into any shell
  (`verification/FR-990`, `verification/FR-055`).

## Impact

- `packages/gatehouse/lib/gatehouse/steps.ex`
- `packages/gatehouse/CHANGELOG.md`
