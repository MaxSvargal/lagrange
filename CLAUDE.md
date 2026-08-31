<!-- usage-rules-start -->
<!-- ash-start -->
## ash usage
_A declarative, extensible framework for building Elixir applications._

@deps/ash/usage-rules.md
<!-- ash-end -->
<!-- ash:actions-start -->
## ash:actions usage
@deps/ash/usage-rules/actions.md
<!-- ash:actions-end -->
<!-- ash:aggregates-start -->
## ash:aggregates usage
@deps/ash/usage-rules/aggregates.md
<!-- ash:aggregates-end -->
<!-- ash:authorization-start -->
## ash:authorization usage
@deps/ash/usage-rules/authorization.md
<!-- ash:authorization-end -->
<!-- ash:calculations-start -->
## ash:calculations usage
@deps/ash/usage-rules/calculations.md
<!-- ash:calculations-end -->
<!-- ash:code_interfaces-start -->
## ash:code_interfaces usage
@deps/ash/usage-rules/code_interfaces.md
<!-- ash:code_interfaces-end -->
<!-- ash:code_structure-start -->
## ash:code_structure usage
@deps/ash/usage-rules/code_structure.md
<!-- ash:code_structure-end -->
<!-- ash:data_layers-start -->
## ash:data_layers usage
@deps/ash/usage-rules/data_layers.md
<!-- ash:data_layers-end -->
<!-- ash:exist_expressions-start -->
## ash:exist_expressions usage
@deps/ash/usage-rules/exist_expressions.md
<!-- ash:exist_expressions-end -->
<!-- ash:generating_code-start -->
## ash:generating_code usage
@deps/ash/usage-rules/generating_code.md
<!-- ash:generating_code-end -->
<!-- ash:migrations-start -->
## ash:migrations usage
@deps/ash/usage-rules/migrations.md
<!-- ash:migrations-end -->
<!-- ash:query_filter-start -->
## ash:query_filter usage
@deps/ash/usage-rules/query_filter.md
<!-- ash:query_filter-end -->
<!-- ash:querying_data-start -->
## ash:querying_data usage
@deps/ash/usage-rules/querying_data.md
<!-- ash:querying_data-end -->
<!-- ash:relationships-start -->
## ash:relationships usage
@deps/ash/usage-rules/relationships.md
<!-- ash:relationships-end -->
<!-- ash:testing-start -->
## ash:testing usage
@deps/ash/usage-rules/testing.md
<!-- ash:testing-end -->
<!-- phoenix:ecto-start -->
## phoenix:ecto usage
@deps/phoenix/usage-rules/ecto.md
<!-- phoenix:ecto-end -->
<!-- phoenix:elixir-start -->
## phoenix:elixir usage
@deps/phoenix/usage-rules/elixir.md
<!-- phoenix:elixir-end -->
<!-- phoenix:html-start -->
## phoenix:html usage
@deps/phoenix/usage-rules/html.md
<!-- phoenix:html-end -->
<!-- phoenix:liveview-start -->
## phoenix:liveview usage
@deps/phoenix/usage-rules/liveview.md
<!-- phoenix:liveview-end -->
<!-- phoenix:phoenix-start -->
## phoenix:phoenix usage
@deps/phoenix/usage-rules/phoenix.md
<!-- phoenix:phoenix-end -->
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

- Specs live in `openspec/`. `openspec/specs/<capability>/spec.md` is how the system behaves today, one capability per `Ash.Domain` (run `mix run --no-start ops/scripts/domain_inventory.exs` for the list); `openspec/changes/<change-id>/` is what someone proposes. The source of truth is amended only by archiving a completed change, never by direct edit. The Spec Kit corpus that preceded it is frozen at `docs/legacy/specify/` and `mix precommit` fails on any edit to it -- it is the audit trail, and where it and the code disagree the code wins. `openspec/BOOTSTRAP.md` is the migration state; `openspec/constitution.md` is what a change is checked against; `openspec/MIGRATION-LEDGER.md` classifies each frozen bundle on code evidence rather than on its own checkboxes.
- The `<!-- ash-derived:start -->` regions of a capability spec are generated. Never hand-edit one: run `mix openspec.ash.sync`, which also prints the public actions still missing a `description`. Principle III makes that description the reason no prose has to restate a declared fact, so write it on the action rather than in the spec. `--check` gates only the capabilities already under `openspec/specs/`, so seeding one opts its whole domain into the rule.
- Use `mix precommit` when you are done with all changes and fix any pending issues. It is the fast gate -- compile with warnings as errors, unused-dependency check, format check, frozen-corpus check, `openspec.ash.sync --check` -- and runs on every `git commit`.
- Use `mix prepush` for the same five checks plus the full test suite. `.githooks/pre-push` runs it, so a red commit can exist locally but a red push cannot. `mix setup` installs the hook by setting `core.hooksPath`.
- While iterating, run `mix test --exclude real_schemas` in `apps/axonn` rather than the whole suite. MEASURED 2026-08-23 on a 14-core host: the full app is 132s for 1309 tests, and `--exclude real_schemas` is **27.6s for 793 tests** -- the 517 `:real_schemas` tests are 40% of the count and 80% of the clock. They are `async: false` by construction (`Axonn.DataCase` refuses `async: true` on them, because `:real_schemas` puts the whole repo in `:auto` mode and truncates shared tables), so they serialize on one core no matter how many the machine has. Run the excluded half before pushing, not on every edit.
- The cost of a `:real_schemas` test is the test, not the harness. MEASURED at the same time, and each of these was a candidate for optimisation that turned out not to be worth doing: provisioning a tenant is 18ms, `CREATE SCHEMA` is 1ms, and the whole per-test sweep is 20ms -- 10.4s across 509 sweeps, 9% of the run. `synchronous_commit = off` on the test database changed nothing (118.8s to 119.8s). Pooling tenant schemas would recover about 9s of 116s.
- Tests that need something this machine may not have are a TIER, excluded by default and turned on by ONE documented switch. `AXONN_INTEGRATION_CLI=1` un-excludes `:integration_cli` *and* turns the `Axonn.Agents.Roles.Model.Guard` boot check back on, so the tier and the guard cannot disagree about whether a run launches the real agent CLI. Export the credential first (`export ANTHROPIC_API_KEY=...`), never inline on the command line -- an inline assignment lands in `sh`'s world-readable argv, which is how an operator's OAuth token once reached a transcript. `:integration_caddy` is the same shape for a real Caddy and needs `docker compose -f docker/compose.dev.yml --profile routing up -d`.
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

### Triage states

No labels — a change's state lives in its `.openspec.yaml` (`status` + `autonomy`, with `autonomy` derived from `blast_radius`). See `docs/agents/triage-labels.md`.

### Skill routing

107 skills installed, one named per situation. Never `to-tickets`/`to-spec`/`wayfinder`/`triage` (OpenSpec owns those) or `domain-modeling`/`grill-with-docs` (they write the forbidden `CONTEXT.md` and `docs/adr/`). See `docs/agents/skills.md`.

### Domain docs

`openspec/constitution.md` → `openspec/project.md` → the Ash DSL → `openspec/specs/<capability>/` → `openspec/adr/`. No `CONTEXT.md` or `docs/adr/`; do not create them. See `docs/agents/domain.md`.
