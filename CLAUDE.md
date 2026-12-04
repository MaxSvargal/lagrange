# Lagrange

A generic agent framework: the Elixir packages under `packages/` (`lagrange_*`, and the gate tooling `gatehouse` and `gatehouse_openspec`), built on Ash Framework 3.x. A product depends on them by path or hex; no package names a product.

## Project guidelines

<!-- Maintainers: an index. A rule stays here only if missing it is costly and it
fits one line. Each long form, with its measurements, lives once in docs/agents/. -->

### The user rule

**The user's experience comes first, in every recommendation and every solution.** Rank options by what the person using a product built on the framework experiences, ahead of implementation convenience, strictness or purity, and lead with the option that serves them best. Never refuse, block or fail a person's action over a defect the platform can tolerate, record or repair: accept the input, log the issue where the next stage will see it, and let that stage fix it. Refuse only when going ahead would harm the person: lost data, broken tenant isolation, a wrong charge, a security hole. (unenforced)

### The smallest complete change

- Take the first option that fully works: skip it → reuse what the codebase has (the Ash/Phoenix way counts) → stdlib → an installed dependency → the minimum new code. Deletion beats addition.
- No abstraction, wrapper, option, config or for-later code nobody asked for. Keep the existing layers and conventions. Name what you skipped in one line.
- Lazy about the solution, never the change: reach every caller, test and fixture it breaks. Bug fix: find every caller first, fix the root cause once in shared code. Code you move keeps its validation and error handling. (unenforced)
- Between equal-size options, take the one correct on edge cases. Shortest diff wins once you know everything it must touch; a one-liner that needs decoding is not short. (unenforced)
- End the reply with one or two lines: what you skipped or did not check, and any risk.

### Never miss these

- Search with the Grep tool or `git grep`: `grep -r` and `find` descend into `.claude/worktrees/`.
- Specs change only by archiving a completed change, never by direct edit. (check: obligation lock)
- Credentials: `export CLAUDE_CODE_OAUTH_TOKEN=...` first. Never inline on a command line: argv is world-readable. (unenforced)
- Code carries no narrative. Intent, rationale and decisions live in the OpenSpec change; history lives in git. A module gets a short `@moduledoc` (its job and requirement id) and a public function a short `@doc` only when the name does not say it. No comments that restate the code, the spec or the task, or tell how or why an agent arrived at it (`docs/agents/conventions.md`, "Comments").
- A package names no product, takes behaviour as modules and callbacks, and reads `Application` env only in Config. (check: package_surface, ops/baselines/old_names.tsv)

### Gates

- An agent's, runner's or orchestrator's commit is the gate: the `pre-commit` hook runs `precommit` on the staged tree, refusing a red one. A lane commits once, at its end (`mix gatehouse.openspec.task_commit CHANGE --ticked`, Bash timeout 600000); iterate with `mix gatehouse.step NAME`, and run `mix precommit` only as an optional dry run. Fix what it reports. Steps the diff cannot affect skip; a step on unchanged inputs is `cached`. One run reports every failing step with its fix; `mix fix` applies the mechanical ones. Its steps are `Ops.Gates` in `ops/lib/gates.ex`, tabled by `mix gatehouse.brief --gates`.
- `precommit` checks the packages; `mix openspec.check` checks the process (OpenSpec tree, ids, status, scenario links, doc references) and gatehouse's `pre-push` hook runs it on every push. Run it yourself before pushing a change to `openspec/`.
- `mix prepush` runs `precommit`'s steps over the whole tree and adds `openspec.check` and the packages' and `ops`' suites, run side by side. Only a loop's train or main verdict and the orchestrator start it; a lane or an agent is refused with exit 77 and hands back with `prepush=skipped` (`gates/FR-1580`). Sobelow runs in both: `precommit` scans the changed packages, `prepush` every package. CI runs it through `.gitlab-ci.yml`; a product's pipeline extends `ci/gate.gitlab-ci.yml`.

### Long forms, in `docs/agents/`

- Where code lives: `codemap.md`. Read it before searching.
- Host roles, the generated playbook, converging a host, Molecule: `packages/lagrange_host/usage-rules/hosts.md`.
- Ash or Phoenix work: load the `ash-framework` or `phoenix-framework` skill first. Stack, specs, naming and Elixir rules: `conventions.md`.
- Tests: `testing.md`. While iterating, run only the package you are editing: `cd packages/<p> && MIX_DEPS_PATH="$PWD/../../deps" mix test`.
- Baseline against `main`; out-of-scope failures: `baseline-and-collisions.md`.
- Skills and sub-agents: `skills.md`. Work tracking: `issue-tracker.md`. Domain sources: `domain.md`.
