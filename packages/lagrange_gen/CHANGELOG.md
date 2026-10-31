# Changelog

## Unreleased

- Generated applications read `LAGRANGE_*` names and `.lagrange/plan.json`, and old ones keep theirs (`deployment/FR-121`).
- `mix lagrange_gen.prewarm.lock` hands `prewarm-build.sh` its inputs as
  `MIX_EXS_BASE64` and `MIX_LOCK_BASE64`.
- `mix lagrange.upgrade` puts `mix.exs`, `mix.lock` and `deps/lagrange` back
  at the old ref when `deps.update` or an upgrader fails, so a re-run applies
  every step; `--from <ref>` runs the upgraders from a ref other than the pin's.
- `mix lagrange.upgrade` runs `mix lagrange.host.playbook` before the gate
  when the product's `site.yml` is generated (`deployment/FR-095`).
- `mix lagrange_gen.prewarm.lock` runs `lagrange_hosting`'s `prewarm-build.sh`.

- `mix lagrange.install` names its removal date, 2026-12-31.
- `mix lagrange.upgrade <ref>` moves a product's Lagrange pin in one
  command: the `ref:`, `mix deps.update lagrange`, each used package's
  `<package>.upgrade <old> <new>`, `mix precommit`, and a commit message in
  `tmp/lagrange_upgrade_message.txt` with the log and CHANGELOG lines between
  the refs. It never commits; `--dry-run` writes nothing and `--json`
  prints the steps (`platform/FR-075`). `mix deps.update lagrange` fetches
  the ref from the framework checkout, so a ref not yet pushed works; a
  `LAGRANGE_PATH` ref on none of its branches is refused with the command
  that branches it.
- `mix lagrange_gen.install` (formerly `mix lagrange.install`, which still
  runs it) gives a product on Lagrange its agent setup: a
  `usage_rules` configuration that builds the `lagrange-framework` skill
  (and `ash-framework` and `phoenix-framework` for a direct dependency)
  and syncs the `openspec-*` skills, `AGENTS.md` and `CLAUDE.md`, a
  `setup` alias that links the OpenSpec schemas and the git hooks, the
  `precommit`, `prepush` and `openspec.check` aliases those hooks run in
  the `test` environment, the `gatehouse` and `gatehouse_openspec`
  dependencies, a default `.gatehouse.exs` and `/openspec/schemas` in
  `.gitignore`. A second run changes nothing a product configured.

### Breaking

- `LagrangeGen.Plan.path/0` is no longer public. Read the plan with `LagrangeGen.Plan.read/0`, which also finds a plan under its old name.
- `Mix.Tasks.Lagrange.Install.usage_rules/1` is private to
  `Mix.Tasks.LagrangeGen.Install`.
- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeGen.Base.root/0`, `LagrangeGen.Build.form_path/2` and
  `LagrangeGen.router/1`.
