<!-- usage-rules-start -->
<!-- usage_rules-start -->
## usage_rules usage
_A config-driven dev tool for Elixir projects to manage AGENTS.md files and agent skills from dependencies_

## Using Usage Rules

Many packages have usage rules, which you should *thoroughly* consult before taking any
action. These usage rules contain guidelines and rules *directly from the package authors*.
They are your best source of knowledge for making decisions.

## Modules & functions in the current app and dependencies

When looking for docs for modules & functions that are dependencies of the current project,
or for Elixir itself, use `mix usage_rules.docs`

```
# Search a whole module
mix usage_rules.docs Enum

# Search a specific function
mix usage_rules.docs Enum.zip

# Search a specific function & arity
mix usage_rules.docs Enum.zip/1
```


## Searching Documentation

You should also consult the documentation of any tools you are using, early and often. The best 
way to accomplish this is to use the `usage_rules.search_docs` mix task. Once you have
found what you are looking for, use the links in the search results to get more detail. For example:

```
# Search docs for all packages in the current application, including Elixir
mix usage_rules.search_docs Enum.zip

# Search docs for specific packages
mix usage_rules.search_docs Req.get -p req

# Search docs for multi-word queries
mix usage_rules.search_docs "making requests" -p req

# Search only in titles (useful for finding specific functions/modules)
mix usage_rules.search_docs "Enum.zip" --query-by title
```


<!-- usage_rules-end -->
<!-- usage-rules-end -->

## Project guidelines

<!-- Maintainers: generated above `usage-rules-end` by `mix usage_rules.sync`;
edit below it. An index: a rule stays here only if missing it is costly and it
fits one line. Each long form, with its measurements, lives once in docs/agents/. -->

### The product rule

**The user's experience comes first, in every recommendation and every solution.** Rank options by what the person using the product experiences, ahead of implementation convenience, strictness or purity, and lead with the option that serves them best. Never refuse, block or fail a person's action over a defect the platform can tolerate, record or repair: accept the input, log the issue where the next stage will see it, and let that stage fix it. Refuse only when going ahead would harm the person: lost data, broken tenant isolation, a wrong charge, a security hole. Example: a design is a prototype. If a browser renders it, it is valid input for the build, and anything malformed in it (nested forms, stray inputs) is context for the planner and coder. (unenforced)

### The smallest complete change

- Take the first option that fully works: skip it → reuse what the codebase has (the Ash/Phoenix way counts) → stdlib → an installed dependency → the minimum new code. Deletion beats addition.
- No abstraction, wrapper, option, config or for-later code nobody asked for. Keep the existing layers and conventions. Name what you skipped in one line.
- Lazy about the solution, never the change: reach every caller, test and fixture it breaks. Bug fix: find every caller first, fix the root cause once in shared code. Code you move keeps its validation and error handling. (unenforced)
- Between equal-size options, take the one correct on edge cases. Shortest diff wins once you know everything it must touch; a one-liner that needs decoding is not short. (unenforced)
- End the reply with one or two lines: what you skipped or did not check, and any risk.

### Never miss these

- Search with the Grep tool or `git grep`: `grep -r` and `find` descend into `.claude/worktrees/` and `.specstory/`.
- Specs change only by archiving a completed change, never by direct edit. Never hand-edit an `<!-- ash-derived:start -->` region: change the resource, run `mix openspec.ash.sync`. (check: openspec.ash.sync)
- Never edit `docs/legacy/`, the frozen corpus; `precommit` fails on it. Where it disagrees with the code, the code wins. (check: frozen corpus)
- Credentials: `export CLAUDE_CODE_OAUTH_TOKEN=...` first. Never inline on a command line: argv is world-readable. (unenforced)
- Code carries no narrative. Intent, rationale and decisions live in the OpenSpec change; history lives in git. A module gets a short `@moduledoc` (its job and requirement id) and a public function a short `@doc` only when the name does not say it. No comments that restate the code, the spec or the task, or tell how or why an agent arrived at it (`docs/agents/conventions.md`, "Comments").
- Do the work yourself by default; a sub-agent costs ~200k tokens and buys no time while tests are the bottleneck. Delegate only by concurrency: sequential work on shared files is one agent end to end, never one agent per task group (`docs/agents/skills.md`, "Sub-agents"). (unenforced)

### Gates

- Run `mix precommit` when you are done and fix everything it reports. It also runs on every `git commit` a Claude Code session makes (the `elixir` plugin's hook). Steps the diff cannot affect skip, so a clean warm tree takes about 5 s, most of it `compile`. One run reports every failing step with its fix; `mix fix` applies the mechanical ones. Its steps are `Ops.Gates` in `ops/lib/gates.ex`, tabled in `docs/agents/gates.md` (generated; `mix gates.check --write`).
- `precommit` checks the product; `mix openspec.check` checks the process (OpenSpec tree, ids, status, fault records, doc references) and `.githooks/pre-push` runs it on every push. Run it yourself before pushing a change to `openspec/`.
- `mix prepush` runs `precommit`'s steps over the whole tree and adds `openspec.check`, Sobelow and the apps' and the kit's suites, run side by side. `.githooks/pre-push` runs it only for a push to `main`; other pushes get `openspec.check` alone. Why each step sits where it does: `docs/agents/gates.md`.

### Long forms, in `docs/agents/`

- Before editing a context: `mix axonn.context.brief <Context>` prints its layer, callees, resources, requirements, test command and the gates on its files. (check: apps/axonn/test/mix_tasks/context_brief_test.exs)
- Where code lives: `codemap.md`. Read it before searching.
- Ash or Phoenix work: load the `ash-framework` or `phoenix-framework` skill first. Stack, specs, naming, Elixir and web rules: `conventions.md`.
- Tests: `testing.md`. While iterating, run only the module you are editing.
- Baseline against `main`; out-of-scope failures: `baseline-and-collisions.md`.
- Skills and sub-agents: `skills.md`. Work tracking: `issue-tracker.md`. Domain sources: `domain.md`.
