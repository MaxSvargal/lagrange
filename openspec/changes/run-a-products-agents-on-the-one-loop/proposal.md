## Why

Axonn runs its agents on a second loop system: pawl, through `.loop/conf.sh` (450 lines), `docker/compose.loop.yml` (65), `Dockerfile.loop` (162) and `loop-provision.sh` (76). Its last run was 2026-10-13. Its `.claude/settings.json` registers `pawl hook derived-zone` and `pawl hook change-context` for every session, so once `retire-the-pawl-adapter-from-the-plugin` lands and pawl leaves a machine, every Axonn session runs two hooks that exit 2. Lagrange's loop (`lagrange_loop`, `mix lagrange.loop`) is the one the framework maintains, and `let-a-product-run-its-own-development-through-the-loop` gives a product the `loop:` keys to adopt it.

Two guards are missing on the framework side. Lagrange's plugin ships `contract-guard.sh` (`testing/FR-1035`) but registers it only in Lagrange's own `.claude/settings.json`, so a product with the plugin can write a change's `contract.yaml`. And nothing in the plugin or the loop refuses an edit inside an `<!-- ash-derived:start -->` region, or a loop agent's `mix ecto.drop`, `mix ash.codegen` without `--check` or deleted test: Axonn gets those from pawl's `derived-zone` hook and its own `guard-bash.sh` (114 lines). Every Lagrange product uses Ash and OpenSpec, so these rules are the framework's, not one product's.

## What Changes

- **The plugin guards contracts and derived regions in every project** (`testing/FR-1205`): `hooks.json` registers `contract-guard.sh` on `Edit|Write|MultiEdit`, and a new `derived-region-guard.sh` refuses an edit whose old or new text crosses an `ash-derived` marker, pointing to `mix gatehouse.openspec.ash_sync`. Lagrange's own `.claude/settings.json` drops its separate registration.
- **A loop agent cannot pass a gate by removing it** (`coding-loop/FR-291`): the loop's settings layer (`Lagrange.Loop.Prompt.settings/0`) adds a `PreToolUse` Bash guard, active only in loop sessions, that refuses `mix ecto.drop` and `ecto.reset`, `psql` issuing `DROP` or `TRUNCATE`, `mix ash.codegen`, `mix gatehouse.openspec.ash_sync` or a product alias of it without `--check`, `rm` of a `_test.exs`, `--no-verify`, a force push, `git reset --hard`, and `openspec archive`. A product adds patterns through `loop: [guard: [deny:]]`.
- **Axonn moves to the one loop.** It deletes `.loop/`, `docker/compose.loop.yml`, `Dockerfile.loop`, `loop-provision.sh`, `.claude/hooks/guard-bash.sh` and the `pawl hook` entries, sets `loop:` keys (`gate_commands`, `prepare`, `landing`), and keeps `guard-forbidden-docs.py` and `inject-change-context.sh` as its own hooks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the plugin registers the contract and derived-region guards.
- `coding-loop`: the loop's settings layer carries a Bash guard.

## Impact

- `packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json`, `scripts/derived-region-guard.sh` (new); Lagrange's `.claude/settings.json`.
- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` and `config.ex` (`guard:` key).
- Axonn: the deletions above, `loop:` keys in `.gatehouse.exs`, and `.claude/settings.json` without pawl.

## Non-Goals

- Running Axonn's loop on the dev server. Standing permission 9 covers RESHER only; that is the owner's call, after this lands.
- Axonn's `test-hooks.sh` beyond its cases for the two kept hooks.
- The loop's own scheduling, landing or claims.
- A security boundary: the guard matches command strings and stops accidents, not circumvention; the worktree and the runner's scope check stay the containment.

## Assumptions

- `retire-the-pawl-adapter-from-the-plugin` lands first or together; until then pawl's hooks still resolve on machines that have pawl.
- Axonn's `gate_commands` map its pawl gate names to `mix precommit` and `mix openspec.check`.

## Consumers

- Axonn's `.claude/settings.json` (`pawl hook derived-zone`, `pawl hook change-context`) and `.claude/hooks/guard-bash.sh` use these today.
  Cost: one plugin script, two `hooks.json` entries, one settings-layer hook in the loop and one `loop:` key.
  Escape hatch: `loop: [guard: [deny:]]` adds patterns; a project that must edit a derived region by hand runs `mix gatehouse.openspec.ash_sync` instead, as `testing` already requires.
- Reelsberry gains both plugin guards with the plugin, and the loop guard when it runs the loop.
