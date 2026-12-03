## Context

Axonn at `0b9ecfdd9`, Lagrange at `e0e5e1e19`.

### Diff evidence

| Piece | Axonn (pawl) | Lagrange | Wins |
|---|---|---|---|
| Loop runner | pawl via `.loop/conf.sh` 450, `docker/compose.loop.yml` 65, `Dockerfile.loop` 162, `loop-provision.sh` 76; dormant since 2026-10-13 | `lagrange_loop`, `mix lagrange.loop`, `loop:` keys (`let-a-product-run-its-own-development-through-the-loop`) | Lagrange's |
| Contract guard | none of its own | `contract-guard.sh` in the plugin, registered only in Lagrange's `.claude/settings.json` | Lagrange's, registered by the plugin |
| Derived regions | `pawl hook derived-zone` on every session | none | Axonn's rule, rewritten as a plugin script |
| Change context | `pawl hook change-context` plus `inject-change-context.sh` (`mix openspec.ash.verify` on the active change) | `session-start.sh` prepares the checkout, prints no change context | Axonn's script stays product config; pawl's half goes |
| Bash guard | `guard-bash.sh` 114, loop-only: grader writes, `ash.codegen`/`openspec.ash.sync` without `--check`, `rtk proxy`, `ecto.drop`/`reset`, filtered test run as gate, `rm` of tests, psql DDL; pawl's half adds `--no-verify`, force push, hard reset, `openspec archive`, branch delete, `gh` | none in the loop's settings layer (`Prompt.settings/0` has only the soft-limit hook) | Axonn's rules in the loop, minus `rtk proxy` (one person's tool) and grader writes (pawl's freeze); `gh` and branch delete stay with the runner's scope check |
| Forbidden docs | `guard-forbidden-docs.py` (`CONTEXT.md`, `docs/adr/`) | none | Product config: another product may keep ADRs elsewhere |

## Goals / Non-Goals

**Goals:** one loop; no hook that depends on pawl; guards every Lagrange project needs ship with the framework.

**Non-Goals:** see proposal.

## Decisions

### D1. The plugin registers both edit guards

`hooks.json` gains a `PreToolUse` entry on `Edit|Write|MultiEdit` running `contract-guard.sh` and `derived-region-guard.sh`. The new script reads the file's content around `old_string` and refuses when the edit's span intersects a marked region. Rejected: guarding in a gate only, which lets a session spend turns on edits `mix gatehouse.openspec.ash_sync` then reverts.

### D2. The Bash guard lives in the loop's settings layer

`Prompt.settings/0` adds a `PreToolUse` Bash hook running `mix lagrange.loop guard`, which reads the command from stdin and matches the framework's list plus `loop: [guard: [deny:]]`. Being in the layer makes it loop-only, as Axonn's is. Rejected: the plugin, which would block a person's own `mix ecto.reset` at a terminal session.

### D3. What Axonn keeps

`guard-forbidden-docs.py` and `inject-change-context.sh`, registered in its `.claude/settings.json` without the pawl entries, and its `test-hooks.sh` cases for those two.

### D4. Enforcement

The four scenarios have tests in `proposed/contract.yaml`. A plugin test fails when a script under `scripts/` that names a hook event is not registered in `hooks.json`.

### Reuse record

| Candidate | Verdict |
|---|---|
| `contract-guard.sh` | Adopted; registration moves into `hooks.json` |
| `Lagrange.Loop.Prompt.settings/0` | Extended with the Bash guard |
| `Gatehouse.OpenSpec.AshSync` marker constants | Adopted by the region guard's test to build fixtures |
| Axonn's `guard-bash.sh` rule list | Adopted as the framework list, minus two rows (diff table) |

## Risks / Trade-offs

- [The region guard blocks `mix gatehouse.openspec.ash_sync` itself] → It guards agent `Edit`/`Write` tools only; the task writes files directly.
- [A product relies on pawl's hooks between the two changes] → This change depends on `retire-the-pawl-adapter-from-the-plugin`; Axonn's migration drops the entries in the same commit as it takes the pin.

## Migration Plan

1. Plugin guards, then the loop guard.
2. Axonn, after the pin: drop the pawl hook entries, delete the loop files and `guard-bash.sh`, set `loop:` keys, run `mix lagrange.loop setup` and one attended run on a scratch change locally.
3. Running Axonn's loop on the dev server is the owner's decision.
4. Rollback: re-pin; Axonn's deleted files are in git.
