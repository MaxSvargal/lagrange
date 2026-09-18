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
<!-- usage_rules:elixir-start -->
## usage_rules:elixir usage
# Elixir Core Usage Rules

## Pattern Matching
- Use pattern matching over conditional logic when possible
- Prefer to match on function heads instead of using `if`/`else` or `case` in function bodies
- `%{}` matches ANY map, not just empty maps. Use `map_size(map) == 0` guard to check for truly empty maps

## Error Handling
- Use `{:ok, result}` and `{:error, reason}` tuples for operations that can fail
- Avoid raising exceptions for control flow
- Use `with` for chaining operations that return `{:ok, _}` or `{:error, _}`

## Common Mistakes to Avoid
- Elixir has no `return` statement, nor early returns. The last expression in a block is always returned.
- Don't use `Enum` functions on large collections when `Stream` is more appropriate
- Avoid nested `case` statements - refactor to a single `case`, `with` or separate functions
- Don't use `String.to_atom/1` on user input (memory leak risk)
- Lists and enumerables cannot be indexed with brackets. Use pattern matching or `Enum` functions
- Prefer `Enum` functions like `Enum.reduce` over recursion
- When recursion is necessary, prefer to use pattern matching in function heads for base case detection
- Using the process dictionary is typically a sign of unidiomatic code
- Only use macros if explicitly requested
- There are many useful standard library functions, prefer to use them where possible

## Function Design
- Use guard clauses: `when is_binary(name) and byte_size(name) > 0`
- Prefer multiple function clauses over complex conditional logic
- Name functions descriptively: `calculate_total_price/2` not `calc/2`
- Predicate function names should not start with `is` and should end in a question mark.
- Names like `is_thing` should be reserved for guards

## Data Structures
- Use structs over maps when the shape is known: `defstruct [:name, :age]`
- Prefer keyword lists for options: `[timeout: 5000, retries: 3]`
- Use maps for dynamic key-value data
- Prefer to prepend to lists `[new | list]` not `list ++ [new]`

## Mix Tasks

- Use `mix help` to list available mix tasks
- Use `mix help task_name` to get docs for an individual task
- Read the docs and options fully before using tasks

## Testing
- Run tests in a specific file with `mix test test/my_test.exs` and a specific test with the line number `mix test path/to/test.exs:123`
- Limit the number of failed tests with `mix test --max-failures n`
- Use `@tag` to tag specific tests, and `mix test --only tag` to run only those tests
- Use `assert_raise` for testing expected exceptions: `assert_raise ArgumentError, fn -> invalid_function() end`
- Use `mix help test` to for full documentation on running tests

## Debugging

- Use `dbg/1` to print values while debugging. This will display the formatted value and other relevant information in the console.

<!-- usage_rules:elixir-end -->
<!-- usage_rules:otp-start -->
## usage_rules:otp usage
# OTP Usage Rules

## GenServer Best Practices
- Keep state simple and serializable
- Handle all expected messages explicitly
- Use `handle_continue/2` for post-init work
- Implement proper cleanup in `terminate/2` when necessary

## Process Communication
- Use `GenServer.call/3` for synchronous requests expecting replies
- Use `GenServer.cast/2` for fire-and-forget messages.
- When in doubt, use `call` over `cast`, to ensure back-pressure
- Set appropriate timeouts for `call/3` operations

## Fault Tolerance
- Set up processes such that they can handle crashing and being restarted by supervisors
- Use `:max_restarts` and `:max_seconds` to prevent restart loops

## Task and Async
- Use `Task.Supervisor` for better fault tolerance
- Handle task failures with `Task.yield/2` or `Task.shutdown/2`
- Set appropriate task timeouts
- Use `Task.async_stream/3` for concurrent enumeration with back-pressure

<!-- usage_rules:otp-end -->
<!-- usage-rules-end -->

## Project guidelines

- **The user's experience comes first, in every recommendation and every solution.** Rank options by what the person using the product experiences, ahead of implementation convenience, strictness or purity, and lead with the option that serves them best. Never recommend refusing, blocking or failing a person's action over a defect the platform can tolerate, record or repair itself: accept the input, log the issue where the next stage will see it, and let that stage fix it. A refusal is right only when going ahead would harm the person: lost data, broken tenant isolation, a wrong charge, a security hole. For example, a design is a prototype. If a browser renders it, it is valid input for the build, and anything malformed in it (nested forms, stray inputs) is context for the planner and coder, not a reason to refuse.
- The framework rules are not in this file. Touching a resource, action, policy, calculation, aggregate or migration: load the `ash-framework` skill first. Touching the web layer -- LiveView, HEEx, components, controllers, forms: load `phoenix-framework`. Both carry the full `usage-rules` trees on demand. MEASURED 2026-09-01: as `@`-imports they were 63,702 bytes -- 15.9k tokens -- in every session, against a skill body read only by the sessions that need it, and the two copies are byte-identical apart from a six-line SPDX header. The saving is real only if you load the skill; guessing Ash or Phoenix behaviour from memory is what `mix usage_rules.search_docs` and these two skills exist to stop.
- Specs live in `openspec/`. `openspec/specs/<capability>/spec.md` is how the system behaves today, mostly one capability per `Ash.Domain` (run `mix run --no-start ops/scripts/domain_inventory.exs` for that list), plus `studio`, which has no domain and is graded by its scenarios alone -- `mix openspec.ash.sync` iterates domains, so it never visits a prose-primary capability; `openspec/changes/<change-id>/` is what someone proposes. The source of truth is amended only by archiving a completed change, never by direct edit. The Spec Kit corpus that preceded it is frozen at `docs/legacy/specify/` and `mix precommit` fails on any edit to it -- it is the audit trail, and where it and the code disagree the code wins. `openspec/principles.md` is what a change is checked against, and `openspec/config.yaml`'s `context:` block is the subset of it delivered into every prompt. The migration that produced this tree is archived at `docs/legacy/BOOTSTRAP.md`, with `docs/legacy/MIGRATION-LEDGER.md` classifying each frozen bundle on code evidence rather than on its own checkboxes.
- The `<!-- ash-derived:start -->` regions of a capability spec are generated. Never hand-edit one: run `mix openspec.ash.sync`, which also prints the public actions still missing a `description`. Principle III makes that description the reason no prose has to restate a declared fact, so write it on the action rather than in the spec. `--check` gates only the capabilities already under `openspec/specs/`, and as of 2026-09-03 (`seed-every-capability-spec`, answering OPEN-003) all eight domain-backed capabilities are seeded -- so the gate now covers every domain and no change has to scope itself around an unseeded one. Seeding a *new* capability still opts its whole domain in at once.
- Use `mix precommit` when you are done with all changes and fix any pending issues. It is the fast gate and runs on every `git commit`: compile with warnings as errors, unused-dependency check, format check, frozen-corpus check, OpenSpec stray-change check, `openspec validate --all` at ERROR level, the cross-change requirement-id collision ceiling, the change-status check, the fault-injection record ceiling (`mutants.check`, moved here by OPEN-020 -- it used to run only in `mix verify`, which nothing invokes), contract-test placement, stale-asset check, `design.lint`, `docs.refs`, `docs.links`, `openspec.ash.sync --check`. ⚠️ This list said "five" while the alias ran eleven steps, and has been wrong twice; count them in `mix.exs` rather than here.
- Use `mix prepush` for the same checks plus the full test suite. `.githooks/pre-push` runs it **only when the push lands on `main`** (any other destination gets `precommit`), and nothing runs the suite at commit time or on a merge. `mix setup` installs the hook by setting `core.hooksPath`. Concurrent full runs are safe: `mix test` goes through `mix axonn.test.container`, one PostgreSQL container per invocation -- unless `AXONN_DB_HOST` is set, which opts out onto one shared server and puts the scheduling back on you. It is unset in `.env` as of 2026-09-09. The database is not the only shared resource, though. `apps/axonn_web`'s endpoint port is hashed from the checkout and `MIX_TEST_PARTITION` (`config/test.exs`; 4879 was one checkout's hash, not a constant), so two web runs of ONE checkout and partition collide -- MEASURED 2026-09-09 the second dies with `:eaddrinuse`, and one that races it fails in unrelated modules -- while web runs from different checkouts or partitions do not. `apps/axonn` and `apps/axonn_web` run in parallel with each other: MEASURED 2026-09-17, 4036/4036 and 1682/1682 side by side, ~6 min against ~11 serial -- and `prepush` does it for you as of 2026-09-18, through `test_side_by_side/1` in the umbrella `mix.exs`, so the note in that file no longer refuses the overlap. ⚠️ Only on a worktree's OWN `_build`: Mix's build lock is keyed on the path string, so worktrees symlinking one `_build` never exclude each other, and that day another checkout's recompile deleted beams mid-run (5 `:beam_lib ... :enoent` failures). Clone it instead -- `cp -Rc <main>/_build/test _build/test` is copy-on-write on APFS and takes about a second.
- While iterating, run the one module you are editing (`mix test path/to/thing_test.exs`, seconds) and keep `mix test --exclude machine_global:true` for the moment before a commit. MEASURED 2026-09-03 on this host: `apps/axonn` is **109.0s for 2202 tests** (5.7s async, 103.3s sync) and `apps/axonn_web` 162.7s for 951. The older `--exclude real_schemas` advice is dead: `ef1ead4e` untagged the 104 modules that never earned the tag, and 5 modules in `apps/axonn` still carry it -- excluding them now saves nothing and hides the tenant tests. `docs/agents/testing.md` is the long form: which run to pick, what earns a tier, what earns `:real_schemas`, and the traps.
- The cost of a `:real_schemas` test is the test, not the harness. MEASURED at the same time, and each of these was a candidate for optimisation that turned out not to be worth doing: provisioning a tenant is 18ms, `CREATE SCHEMA` is 1ms, and the whole per-test sweep is 20ms -- 10.4s across 509 sweeps, 9% of the run. `synchronous_commit = off` on the test database changed nothing (118.8s to 119.8s). Pooling tenant schemas would recover about 9s of 116s.
- Tests that need something this machine may not have are a TIER, excluded by default and turned on by ONE documented switch. `AXONN_INTEGRATION_CLI=1` un-excludes `:integration_cli` *and* turns the `Axonn.Agents.Roles.Model.Guard` boot check back on, so the tier and the guard cannot disagree about whether a run launches the real agent CLI. Export the credential first (`export CLAUDE_CODE_OAUTH_TOKEN=...`, the only name this platform reads --- `ANTHROPIC_API_KEY` is deliberately not one), never inline on the command line -- an inline assignment lands in `sh`'s world-readable argv, which is how an operator's OAuth token once reached a transcript. `:integration_caddy` is the same shape for a real Caddy and needs `docker compose -f docker/compose.dev.yml --profile routing up -d`.
- A missing dependency must not take down runs that never use it. MEASURED 2026-08-23: the guard above ran at boot on every node, so `docker/compose.isolation.yml` died in `mix ecto.setup` for want of `claude` -- and a container whose whole subject is containment reported no census, no gates and no isolation checks at all. `ubuntu-latest` carries no `claude` either. The check now defaults to on and is turned off only in `config/test.exs`, only when the run has not asked for the tier; the tests that genuinely need the binary still call `System.find_executable/1` themselves and still fail without it.
- Search with `git grep`, not `grep -r`. Two ignored trees sit in the working
  directory -- `.claude/worktrees/` (11G, one checkout per in-flight change) and
  `.specstory/` (25M of chat transcripts). MEASURED 2026-09-01: a naive
  `grep -r` matches 289 files inside them against 150 tracked files outside.
  `git grep` and the Grep tool honour `.gitignore`; `grep -r` and `find` do not.
- Use the already included and available `:req` (`Req`) library for HTTP requests, **avoid** `:httpoison`, `:tesla`, and `:httpc`. Req is included by default and is the preferred HTTP client for Phoenix apps

### Phoenix v1.8 guidelines

- **Always** begin your LiveView templates with `<Layouts.app flash={@flash} ...>` which wraps all inner content
- The `MyAppWeb.Layouts` module is aliased in the `my_app_web.ex` file, so you can use it without needing to alias it again
- Anytime you run into errors with no `current_scope` assign:
  - You failed to follow the Authenticated Routes guidelines, or you failed to pass `current_scope` to `<Layouts.app>`
  - **Always** fix the `current_scope` error by moving your routes to the proper `live_session` and ensure you pass `current_scope` as needed
- Phoenix v1.8 moved the `<.flash_group>` component to the `Layouts` module. You are **forbidden** from calling `<.flash_group>` outside of the `layouts.ex` module
- Out of the box, `core_components.ex` imports an `<.icon name="hero-x-mark" class="w-5 h-5"/>` component for hero icons. **Always** use the `<.icon>` component for icons, **never** use `Heroicons` modules or similar
- **Always** use the imported `<.input>` component for form inputs from `core_components.ex` when available. `<.input>` is imported and using it will save steps and prevent errors
- If you override the default input classes (`<.input class="myclass px-2 py-1 rounded-lg">)`) class with your own values, no default classes are inherited, so your
custom classes must fully style the input

### JS and CSS guidelines

- **Use Tailwind CSS classes and custom CSS rules** to create polished, responsive, and visually stunning interfaces.
- Tailwindcss v4 **no longer needs a tailwind.config.js** and uses a new import syntax in `app.css`:

      @import "tailwindcss" source(none);
      @source "../css";
      @source "../js";
      @source "../../lib/my_app_web";

- **Always use and maintain this import syntax** in the app.css file for projects generated with `phx.new`
- **Never** use `@apply` when writing raw css
- **Always** manually write your own tailwind-based components instead of using daisyUI for a unique, world-class design
- Out of the box **only the app.js and app.css bundles are supported**
  - You cannot reference an external vendor'd script `src` or link `href` in the layouts
  - You must import the vendor deps into app.js and app.css to use them
  - **Never write inline <script>custom js</script> tags within templates**

### UI/UX & design guidelines

- **Produce world-class UI designs** with a focus on usability, aesthetics, and modern design principles
- Implement **subtle micro-interactions** (e.g., button hover effects, and smooth transitions)
- Ensure **clean typography, spacing, and layout balance** for a refined, premium look
- Focus on **delightful details** like hover effects, loading states, and smooth page transitions

## Agent skills

### Issue tracker

OpenSpec, not GitHub Issues. Work is tracked as changes under `openspec/changes/<change-id>/`, open decisions as questions under `openspec/questions/`. See `docs/agents/issue-tracker.md`.

### Baselines and collisions

Baseline against `main`, never your merge-base — `git fetch && git log --oneline HEAD..main` before starting and before calling any failure pre-existing. A failure outside your change's scope belongs to the change that owns it: report it, do not fix it. Both rules are injected through `openspec/config.yaml`'s `operations.apply.guidance`. See `docs/agents/baseline-and-collisions.md`.

### Triage states

No labels — a change's state lives in its `.openspec.yaml` (`status` + `autonomy`, with `autonomy` derived from `blast_radius`). See `docs/agents/triage-labels.md`.

### Writing tests

A tier is excluded by default and turned on by ONE documented switch; `@moduletag :real_schemas` is earned only by a module needing two simultaneous connections, and a guard nobody has watched fail is not a guard. See `docs/agents/testing.md`.

### Sub-agents

**At most two at once.** Need a third, wait for the first two to report. MEASURED 2026-09-11 across the 605 transcripts under `~/.claude/projects/*axonn-elixir*`: 86 of the 254 turns that spawned a sub-agent (33.9%) spawned more than two, with a tail at 10, 14, 26, 27 and one turn at **40**. What a wide fan-out spends is the delegating session's attention — every lane reports back into one context window, and a turn that dispatched forty of them cannot read forty answers. Cheaper still is no sub-agent: for a fact you could find with one `git grep`, searching here beats a full context, a prompt and a report you then have to read. The only exception is the user asking for it in this turn — "orchestrate", "run these in parallel". Skills that fan out by design (`pstack:how`, `pstack:arena`) are not their own permission, and neither is your own plan; do not claim a grant the user did not give.

### Skill routing

107 skills installed, one named per situation. Never `to-tickets`/`to-spec`/`wayfinder`/`triage` (OpenSpec owns those) or `domain-modeling`/`grill-with-docs` (they write the forbidden `CONTEXT.md` and `docs/adr/`). See `docs/agents/skills.md`.

### Domain docs

`openspec/principles.md` → `openspec/config.yaml` → `docs/agents/conventions.md` → the Ash DSL → `openspec/specs/<capability>/` → `openspec/adr/`. No `CONTEXT.md` or `docs/adr/`; do not create them. See `docs/agents/domain.md`.
