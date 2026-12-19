## Why

See the size finding in `packages/gatehouse/lib/gatehouse/skill_budget.ex:27` and the context builder in `packages/lagrange_loop/lib/lagrange/loop/pack.ex:29`.

A single extra word in an otherwise usable list can stop work. A diagnostic also loses its value if repeated locations crowd out the next fix.

## What Changes

- Base enforcement on a measured problem or a documented constraint.
- Report oversized skill descriptions and comment blocks. Preserve invalid router findings and all other source rules.
- Keep the context pack limit. Prefer relevant symbols and distinct causes inside it and the repair prompt.

## Capabilities

### Modified Capabilities

- `verification` adds an evidence requirement for agent budgets.

## Impact

Gatehouse, the loop and the workspace's comment rule. No change to resource access, check host capacity or safety cutoffs. A proposed owner setting changes the classification of always-loaded workspace docs. The existing hot-doc mechanism remains available to products.
