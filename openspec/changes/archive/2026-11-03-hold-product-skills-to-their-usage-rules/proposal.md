## Why

A product carries a `.claude/skills/lagrange-framework` skill that `mix usage_rules.sync` builds from the rules at its pin. Nothing reruns it and nothing checks it, so an agent reads rules from an old framework. Reelsberry's copy was 353 commits behind when it was reviewed. Axonn wrote its own gate step for this, and the behaviour belongs in the framework. The sources themselves also drifted: a product's requirement id in a package's rules, titles naming a renamed package, and a getting-started page naming a removed install target.

## What Changes

- `gatehouse` gains a `:usage_rules` step a product names in `gates:`. It runs `mix usage_rules.sync --check` in `dev` and names `mix usage_rules.sync --yes` as its fix.
- `mix lagrange.upgrade` runs the sync after the upgraders and before `precommit`, for a product whose `mix.exs` configures it.
- `mix lagrange_gen.install`'s default `.gatehouse.exs` names the step in both gates. Its moduledoc no longer tells anyone to rerun the sync by hand.
- The rules in `lagrange_kernel`, `lagrange_web_kit` and `lagrange_test_kit` are corrected, and `lagrange_kernel` points at `mix usage_rules.docs` and the DSL cheat sheets.
- `docs/agents/conventions.md` stops advising `search_docs`.

## Non-Goals

- No generator from `@doc`, and no gate that checks the names the rules use.
- No change to a product repository. Each product adopts at its next pin.
- `verification/FR-055` stays in the living spec until Axonn has moved off it.

## Impact

- `packages/gatehouse`: new `Gatehouse.UsageRules`, new step clause. `Steps.defaults/1` is unchanged, so a project that names no `gates:` runs what it ran.
- `packages/lagrange_gen`: `mix lagrange.upgrade` and `mix lagrange_gen.install`.
- Specs: new `verification/FR-990`, modified `platform/FR-075`.
- A product's first bump past this change still runs the old task, so it syncs once by hand.
