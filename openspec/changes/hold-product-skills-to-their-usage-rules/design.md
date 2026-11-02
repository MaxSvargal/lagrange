## Context

`mix usage_rules.sync` turns the usage rules at a product's pin into `.claude/skills/` and the managed part of `AGENTS.md`. It is a dev-only Igniter task. `--check` is an Igniter global that halts the VM when the task would write, so it cannot run inside the gate's own VM. `preferred_envs` sets `Mix.env` and not the OS `MIX_ENV`, so a subprocess inherits the shell's value.

Axonn holds this check locally (`ops/lib/gates.ex`, `ops/lib/gates/runs.ex`). This change moves the behaviour to the framework. Axonn adopts it at its own pin.

## Decisions

**A new id, and `verification/FR-055` stays.** `verification/FR-055` is inherited from the split: it sits in this repo's living spec with its scenarios on the unlinked baseline, and Axonn cites it through `upstream`. Removing it here breaks Axonn's citations before its next pin. The step cites `verification/FR-990`, taken from the top of the range so parallel lines do not meet it. A follow-up removes `verification/FR-055` and its three baseline rows after Axonn has moved.

**The step is named, not a default.** `Gatehouse.Steps.defaults/1` is what a project with no `gates:` runs, and such a project may not have the `usage_rules` dependency. The install writes the dependency and the config together, so the install's `.gatehouse.exs` is where the step becomes default. The kernel starter has no `usage_rules:` config, so its `.gatehouse.exs` does not name the step.

**It belongs in `precommit`.** In a copy of Reelsberry the step took 2.0 to 2.4 seconds inside `mix precommit` and `mix lagrange.upgrade`, and 3.9 seconds alone through `mix gatehouse.step`, which also runs its `compile`. It runs only when the diff reaches its paths. The first run in a checkout with no `_build/dev` took 105.7 seconds through the step and 126.5 seconds as the raw task, once. That is a compile a developer pays anyway, and it is not worth moving the check away from the commit that causes the lag.

**The subprocess forces `dev` and clears `MIX_BUILD_PATH`.** With `MIX_ENV=test` exported the raw task fails with `The task "usage_rules.sync" could not be found`. The test environment does not hold the dependency. A `MIX_BUILD_PATH` from the gate would point the `dev` run at the wrong build. The same env pair is used by `mix lagrange.upgrade`.

**The paths and the fix match Axonn's.** `mix.{exs,lock}` at the root and `.claude/skills/**`, fix `mix usage_rules.sync --yes`. Axonn's own tests then hold when it adopts the step. Two inputs are outside the paths: an umbrella app's `mix.exs` can change the discovered dependencies, and `AGENTS.md`'s managed part is generated too. A hand edit to the managed part fails `--check`, measured. `precommit` does not see either. `prepush` runs whole and does.

**The fix keeps its plain text.** A shell exporting `MIX_ENV=test` cannot run `mix usage_rules.sync --yes`, by hand or through `mix gatehouse.fix`, and the task-not-found error says what is wrong. Wrapping the fix in `env MIX_ENV=dev` would make the named command unlike what a person types, for a shell setup neither product's hook uses.

**`mix lagrange.upgrade` decides from the text of `mix.exs`.** It looks for a `usage_rules:` key. The task runs in the product's project, but the project's config is the part of it the sync reads, and a text check needs no dev build and holds under a test's stand-in project. A product with no config has nothing to resync.

**A failed resync fails the task, and the gate still runs.** It is the same shape as the upgrader steps. The person sees every failure of the bump at once.

**The first bump past this change needs a hand sync.** The task runs from the pinned framework, so the bump that takes this change runs the old task. Measured: it left `.claude/skills/` untouched, and the next step run failed. The changelog says so.

**The skill's `search_docs` section cannot be turned off.** `build_skill_body` writes it unconditionally in `usage_rules` 1.3.0 (`usage_rules.sync.ex:1129`) and in the latest 1.3.1 (`:1126-1129`), with no config key. So there is no install default to set, and the command stays in every generated `SKILL.md`. It is valid for Hex dependencies. The repo's own advice in `docs/agents/conventions.md` goes, and the kernel's rules point at `mix usage_rules.docs` and the DSL cheat sheets.
