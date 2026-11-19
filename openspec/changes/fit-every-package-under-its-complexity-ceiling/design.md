## Context

Related changes, and what each leaves to this one:

- `budget-the-ratchets-with-headroom` (approved) owns the rules this
  change works under: a limit row carries a band and falls only past two
  bands (`verification/FR-1090`); a gate step answers only for the limits
  its diff touched (`verification/FR-1092`); an overflow is `warned`, never a failure
  (`testing/FR-059`). It says
  nothing about a lane that makes an overflow bigger.
- `hand-back-a-lane-after-a-trial-merge` (approved, `testing/FR-1034`)
  owns `mix gatehouse.handback`: it merges the base in a throwaway
  worktree, runs `mix gatehouse.run prepush --json` there and fails only on
  a `failed` or `blocked` step. D6 adds one refusal to it.
- `give-each-loop-role-a-versioned-skill` (approved, `coding-loop/FR-147`)
  owns `lagrange-lane-protocol/SKILL.md`, which `coding-loop/FR-209`
  extends by one rule and keeps under 200 lines.
- `start-and-hand-back-a-lane-by-command` (draft) edits the same
  `Gatehouse.Handback` to write a lane report on every exit
  (`coding-loop/FR-153`) and edits the same skill. D6 keeps this change's
  edit to `check/4` and one new function, so whichever lands second
  rebases over a few lines. The refusal is a failed step in the recorded
  verdict, which is what that report reads, so the two need no further
  contract.
- `pay-down-the-ratchet-rows` (approved) paid the compile-connected,
  byte and cited-id rows. It does not touch `complexity.ceiling`.

### What the gate says today

`Gatehouse.Complexity` has `blocking?: false` and the step ends `warned`
(`testing/FR-299`, `testing/FR-059`). So `mix prepush` on `lane/land-2`
(head `8f58b37f1`) prints the findings below and exits 0 on them. The
premise "the step fails" is true in one sense only: the report names
files in nine packages and counts every one for the land-2 diff, because
that diff touches all of them (`verification/FR-1092`). This change does
not make the step block; it pays the rows, and stops new growth at the
hand-back (D6), which is not a gate step.

### Inventory

`mix gatehouse.limits` on the land-2 head, every complexity row over its
limit, as `measure over row`. `no row` means the package has no
`complexity.ceiling`. Names are counted at the head, whichever diff
caused them.

| Package | Rows over | Plan |
|---|---|---|
| `gatehouse` | `env_vars` 12 over 2 | one environment table, `Gatehouse.Env` (D3); reader for one name (D4) |
| `gatehouse_openspec` | `modules_over_400` 2 over 1 (`ash_sync.ex` 624, `scenario_links.ex` 528); `env_vars` 1 over 0 | split `ash_sync.ex`; shared reader (D4) |
| `lagrange_admin_kit` | `moduledocs_over_15` 4 over 3 | trim one moduledoc |
| `lagrange_ai` | `functions_over_40` 2 over 1 | split one function |
| `lagrange_app` | `functions_over_40` 5 over 4 (`Probe`) | split one function |
| `lagrange_billing` | no row; `modules_over_400` 2 (`Subscriptions` 1069, `Billing` 534) | first row (D2) |
| `lagrange_engine` | `config_keys` 1 over 0; `single_impl_behaviours` 9 over 8 | read the key through the platform reader (D3); inline one behaviour |
| `lagrange_gen` | `functions_over_40` 11 over 7; `config_keys` 1 over 0 | split four functions; read the app env whole (D3) |
| `lagrange_host` | every row 0: `modules_over_400` 1, `functions_over_40` 6, `moduledocs_over_15` 5, `env_vars` 2 | split, trim; read both names from the passed environment (D3) |
| `lagrange_hosting` | no row; modules 13, functions 7, moduledocs 74, config keys 2, behaviours 1 | first row (D2) |
| `lagrange_kernel` | `functions_over_40` 4 over 1 | split three functions |
| `lagrange_loop` | no row; modules 3 (`Runner` 1553), functions 20, moduledocs 4, env vars 2 | shared reader (D4), then first row (D2) |
| `lagrange_model_access` | `functions_over_40` 4 over 2; `moduledocs_over_15` 11 over 9 | split two, trim two |
| `lagrange_site` | `modules_over_400` 2 over 0 (both 401 lines); `config_keys` 1 over 0 | trim two lines; read the app env whole (D3) |
| `lagrange_storage` | no row; modules 6 (`Objects` 963), functions 1, moduledocs 13 | first row (D2) |
| `lagrange_test_kit` | functions 3 over 2, moduledocs 2 over 1, config keys 3 over 2, env vars 5 over 4 | split one, trim one; two reads behind the kit's own readers (D3) |
| `lagrange_web_kit` | functions 10 over 8; moduledocs 53 over 48 | split two, trim five |
| `live_optimistic` | no row; `moduledocs_over_15` 1 | first row (D2) |

Against `main` (snapshot at the same base) the lane added to these
measures: `gatehouse` env vars 9 to 12 and `gatehouse_openspec` modules 1
to 2 and env vars 0 to 1; `lagrange_engine` one function over 40;
`lagrange_host` one function; `lagrange_loop` functions 11 to 20,
moduledocs 1 to 4, modules 1 to 3, env vars 1 to 2; `lagrange_kernel`
two moduledocs. The rest is debt `main` already held.

### Inventory at the rebase

`mix gatehouse.limits` on `lane/complexity-split` at `6fb5ac82b`
(2026-11-19), after tasks 4.1, 5.1, 7.1, 9.2, 11.1, 15.1, 15.2, 16.1 and
19.1. Lanes landed after approval grew several rows; the tasks below are
rebased on these counts, and D9 names what this change holds instead of
paying.

| Package | Rows over at the rebase | Plan |
|---|---|---|
| `gatehouse` | `modules_over_400` 20 over 9, `functions_over_40` 22 over 10, `moduledocs_over_15` 10 over 2, `config_keys` 6 over 2, `env_vars` 29 over 2 | `env_vars` by group 2 (D3); the other four held (D9) |
| `gatehouse_openspec` | `modules_over_400` 4 over 1 (`AshSync` 624, `ScenarioLinks` 534, `PersonQueue` 453, `Status` 425), `functions_over_40` 6 over 3, `moduledocs_over_15` 6 over 2, `env_vars` 1 over 0 | split `ash_sync.ex` (3.1), shared reader (3.2); the rest held (D9) |
| `lagrange_admin_kit`, `lagrange_ai`, `lagrange_site` | none | done (4.1, 5.1, 15.1, 15.2) |
| `lagrange_app`, `lagrange_web_kit` | none | met by later changes; 6.1, 18.1 and 18.2 confirm it |
| `lagrange_billing`, `lagrange_hosting`, `lagrange_storage`, `live_optimistic` | none | first rows written (7.1, 11.1, 16.1, 19.1) |
| `lagrange_canvas` | `config_keys` 1 over 0 (`:lagrange_canvas.attribute_prefix`) | read the app env whole (D3), group 20 |
| `lagrange_engine` | `config_keys` 1 over 0; `single_impl_behaviours` 9 over 8 | as before (8.1, 8.2) |
| `lagrange_gen` | `functions_over_40` 9 over 7 | split two (9.1) |
| `lagrange_host` | `modules_over_400` 2 over 0 (`Playbook` 754, `Molecule` 432), `functions_over_40` 7 over 0, `moduledocs_over_15` 9 over 0, `config_keys` 1 over 0 (`:lagrange_host.converged_marker`), `env_vars` 2 over 0 | split, trim, read from the passed map and the app env whole (10.1 to 10.5) |
| `lagrange_kernel` | `modules_over_400` 13 over 12 (`ConsumptionRecord` 410 the smallest), `functions_over_40` 6 over 1 | move one block (12.2); split five functions (12.1) |
| `lagrange_loop` | no row; modules 12, functions 36, moduledocs 12, config keys 4, env vars 5 | shared reader (13.1), then first row (13.2) |
| `lagrange_model_access` | `functions_over_40` 4 over 2; `moduledocs_over_15` 11 over 9 | as before (14.1, 14.2) |
| `lagrange_test_kit` | functions 4 over 2, moduledocs 4 over 1, config keys 3 over 2, env vars 5 over 4 | split two, trim three, two reads behind the kit's own readers (17.1 to 17.4) |

### Measurements

- Not measured: the wall time of `mix gatehouse.limits --diff` (D5) on
  the land-2 diff. Task 1.2 records it in this section as
  `MEASURED <date>` before the hand-back adopts it.

## Decisions

### D1. A measure over its row is refactored away, behaviour unchanged

Each package group in `tasks.md` removes its measures over the row by
changing structure only. Rules for every group:

- **Tests first where coverage is thin.** A function or module to be
  split is thin when no existing test fails after one of its outputs is
  altered. The task then writes a characterization test that pins the
  current output (inputs to outputs for a function; a golden text for a
  renderer) and shows it green on the base before the split. The task's
  `Fault-injection:` line alters one output of the split code, and its
  `Caught-by:` names the test that failed.
- **Public surface unchanged.** A split keeps every public function where
  its callers find it; a new module is `@moduledoc false` or
  `tier: :internal`, so `api.snapshot` and `surface.baseline` do not
  change (`mix gatehouse.surface` prints nothing new).
- **A moduledoc is trimmed by moving its prose, not deleting it:** into
  the `@doc` of the function it explains, into the package README, or
  into `docs/`, so a reader loses nothing and the moduledoc keeps its
  first paragraph.
- **No test writes the process environment** (`test_put_env`). A
  reader that moves behind a map or a table is tested through that map:
  `with_env` or the `env:` tag where the package has `lagrange_test_kit`,
  else the `env` argument or `:vars` option the reader takes. A case that
  needs the map is red on the base and says so; the unset case is the
  characterization that is green there.
- **A row falls only through the writer.** After a group, `mix
  gatehouse.complexity --write --package DIR` lowers the row by the band
  rule of `verification/FR-1090`. A row is never edited by hand to a lower
  value than the writer gives.
- **Done means** `mix gatehouse.limits` lists no complexity row of the
  package other than the rows D9 holds, the package's tests and `mix precommit` pass, and the group's
  commits touch only that package and the files its task names.

Rejected: moving a row up to the current measure anywhere. It would make
the report quiet and say nothing about whether the code fits. The owner's
condition (D3) rules it out: every package fits under the row it has.

### D2. A first row blesses the measure, and says so

A package with no `complexity.ceiling` gets one from `mix gatehouse.complexity
--write --package DIR` (`verification/FR-1145`, `FR-1146`), as the rule for
a new package says: one row per measure at the current value, never above it.
This is not hand-editing, and a row for a package that had none moves no
existing row. It is also not a pay-down. The five packages are:

- `packages/lagrange_billing/complexity.ceiling`
- `packages/lagrange_hosting/complexity.ceiling`
- `packages/lagrange_loop/complexity.ceiling` (after D4)
- `packages/lagrange_storage/complexity.ceiling`
- `packages/live_optimistic/complexity.ceiling`

They hold the largest modules in the repository (`Lagrange.Loop.Runner`
1553 lines, `Lagrange.Billing.Subscriptions` 1069, `Lagrange.Storage.Objects`
963, `Lagrange.Hosting.DataStore` 605) and twenty functions over 40 lines
in the loop alone. Those floors are the debt, now visible and held from
growing (D6). Paying them is a separate change per package, drafted by
task 21.2; folding them in here would put a rewrite of the loop runner
inside a ratchet clean-up.

### D3. The owner's condition: no ceiling row rises, and the seven overruns are refactored away

The owner approves this change on one condition: none of the seven rows
the first draft proposed to move up stays that way. Every one of the 18
packages fits under the row it has today. No row is edited upward, no
row carries a comment, and the hand-back reads each row at the base (D6),
so a later lane cannot move one either. The rows lanes pushed over after
approval in `gatehouse` and `gatehouse_openspec` are held at their rows,
not raised and not commented (D9).

Seven rows in six packages were the overruns that looked unavoidable.
Each is a name the package reads, and each is removed by reading it in a
different place, with behaviour unchanged and no knob dropped:

| Row | Names | Fit by | Task |
|---|---|---|---|
| `gatehouse` `env_vars` 2 (12 read) | the twelve of the table below | `Gatehouse.Env`, one module that reads the process environment | 2.1 to 2.6 |
| `lagrange_engine` `config_keys` 0 (1 read) | `app.ash_domains` | `Lagrange.Config.get_env/3` | 8.2 |
| `lagrange_gen` `config_keys` 0 (1 read) | `app.lagrange_encapsulates` | the app env read whole once | 9.2 |
| `lagrange_host` `env_vars` 0 (2 read) | `LAGRANGE_PATH`, `LAGRANGE_SERVICES_FILE` | the `vars` map the tasks already pass | 10.4 |
| `lagrange_site` `config_keys` 0 (1 read) | `:lagrange_site.robots_agent` | the app env read whole once | 15.2 |
| `lagrange_test_kit` `config_keys` 2 (3 read) | `:lagrange_app.test_kit`, `:logger.level`, `app.ecto_repos` | the kit's `Config.get_env/3` for the repositories | 17.3 |
| `lagrange_test_kit` `env_vars` 4 (5 read) | five names, below | an `env` map passed in, as `Bucket` does | 17.4 |

What the measure counts, so the fits are not mistaken for hiding: a
config key or variable is counted once per distinct name at a call of
`Application.get_env`, `fetch_env`, `compile_env` or `System.get_env`,
`fetch_env`, `fetch_env!` with a literal name. A fit changes which module
makes that call; it does not change which names the package reads or what
they do. The name stays in the source as a literal in a table, a test, a
doc or a call to the package's own reader. For `gatehouse` the table is
held equal to the README and the reads by `verification/FR-1148`, which
fails a literal read outside `Gatehouse.Env`. For the other five, the row
is the guard: a literal read that comes back is counted again and the
hand-back refuses it (D6).

**`gatehouse`, `env_vars` 12 to at most 2 (in fact 0 literal reads).**
`Gatehouse.Env` holds one table, a key, a name, who sets it and its effect
for each variable, and one reader, `get/2`, that takes a key and an
environment map (`System.get_env()` by default) and answers
`Map.get(env, name)`. `name/1` serves the places that set a variable for a
child (`mutation/runner.ex`, `tests/lanes.ex`). Every `System.get_env` and
`System.fetch_env!` with a literal name in `lib` becomes a call of `get/2`.
The table also holds the names the package reads through a module
attribute or a variable and that the measure never counted (the five
`heavy_run.ex` names, `GATEHOUSE_TEST_PARTITIONS` and the other names
`tests/lanes.ex` passes to `env_count/1`), found by the scan of task 2.1, so
the README lists the whole
surface and not the counted part of it. The twelve counted names, where
each is read now, who sets it, and the decision (all kept, none dropped):

| Name | Read in | Set by | Reason it stays |
|---|---|---|---|
| `CLAUDE_CONFIG_DIR` | `lib/mix/tasks/gatehouse.docs_reads.ex`, moving to `Gatehouse.ClaudeDir` (D4) | Claude Code, the operator | Claude Code's own variable; the transcripts' location |
| `ELIXIR_ERL_OPTIONS` | `lib/gatehouse/deps_audit.ex` | Elixir, the operator | read to append `-kernel standard_io_encoding unicode` for the `mix hex.audit` child VM; dropping it would lose the operator's own flags |
| `GATEHOUSE_ACTOR` | `lib/gatehouse/actor.ex` | the session | names who is acting, which the approval rules of the `verification` specs read |
| `GATEHOUSE_HEAP_CAP` | `lib/gatehouse/capped.ex` | the operator | documented in `packages/gatehouse/CHANGELOG.md`; a machine's limit, not a project's |
| `GATEHOUSE_KEEP_GOING` | `lib/gatehouse/tests/lanes.ex` | the operator, tier preflight | named by `speed-up-the-dev-loop`; the `keep_going:` option is the other way in, but a `mix` alias cannot pass options |
| `GATEHOUSE_LANE_RSS_CAP` | `lib/gatehouse/tests/watch.ex` | the operator | named in `openspec/specs/testing/spec.md` and the CHANGELOG |
| `GATEHOUSE_LOOP` | `lib/gatehouse/bookkeeping/lower.ex`, `lib/gatehouse/events/context.ex` | the loop runner | marks a loop session so the lowering and the event context know it |
| `GATEHOUSE_MEM_RESERVE` | `lib/gatehouse/budget.ex` | the operator | documented in the module's `@doc` and in `keep-lanes-from-filling-the-disk`; a machine's limit |
| `GATEHOUSE_MUTANT_CATCH` | read in `lib/gatehouse/mutation/catch.ex`, set in `lib/gatehouse/mutation/runner.ex` | the gate itself | the channel from a mutation run to the child test VM it starts; an argument cannot reach a VM `mix test` starts |
| `GATEHOUSE_TEST_PASSES` | `lib/gatehouse/tests/recorder.ex`, `risk.ex`, `lanes.ex` | the gate itself | the same channel for the recorded passes |
| `GOLDEN_RECORD` | `lib/gatehouse/tests/golden.ex` | the developer | documented in `packages/gatehouse/usage-rules.md` |
| `XDG_STATE_HOME` | `lib/gatehouse/heavy_run.ex` | the OS, the operator | the XDG base-directory standard; tests override it |

Rejected: one variable (`GATEHOUSE_CAPS="heap=...,rss=...,reserve=..."`)
for the three caps. It renames three documented knobs (a behaviour
change), and a committed `.gatehouse.exs` cannot hold a machine's limit.
Rejected: replacing the two channel variables by a file path argument,
for the reason in their rows. Rejected: dropping a variable to meet the
row; `verification/FR-1148` forbids it without a requirement that changes
the behaviour the variable controlled.

**`lagrange_engine`, `app.ash_domains`.** `resources/1` of
`Mix.Tasks.Lagrange.Engine.Lint.Examples` reads
`Application.get_env(app, :ash_domains, [])` for each host application.
The package already reads its configuration through `Lagrange.Config`
(`lagrange_resource`, 28 files), which `packages/lagrange_engine/mix.exs`
declares as a runtime dependency, so the task calls
`Lagrange.Config.get_env(app, :ash_domains, [])`. The earlier draft looked
at `lagrange_kernel`, which the engine declares `only: :test, optional:
true`, and stopped there; `lagrange_resource` is the reader the package
uses. Same key, same default.

**`lagrange_gen`, `app.lagrange_encapsulates`.**
`LagrangeGen.Encapsulated.Check` reads the key for each dependency app.
`lagrange_gen` does not depend on `lagrange_resource`, and a dependency
edge for one key costs more than the key. The check reads each app's
environment once, `Application.get_all_env(app)`, and looks the key up in
the keyword list with `Keyword.get/3`. Same key, same default, same result
for every app, including one that sets nothing.

**`lagrange_host`, `LAGRANGE_PATH` and `LAGRANGE_SERVICES_FILE`.**
`LagrangeHost` already takes a `:vars` option (the environment as a map,
default `System.get_env()`) and hands it to `LagrangeHost.Proxy.env/1`;
`LAGRANGE_PATH` is read beside it. Both names are looked up in that map
(`Map.get(vars, "LAGRANGE_PATH")`), and `LagrangeHost.ServicesOutdated`
takes the same `:vars` option with the same default. The operator sets
the same variables; tests can now pass a map instead of writing the
process environment.

**`lagrange_site`, `:lagrange_site.robots_agent`.**
`LagrangeSite.Robots.agent/0` keeps its signature and its default
`lagrange-reference`; it reads `Application.get_all_env(:lagrange_site)`
and takes `:robots_agent` with `Keyword.get/3`. The package has no
dependency on `lagrange_resource` and gains none.

**`lagrange_test_kit`.**

- Config keys: `app.ecto_repos` in `queries.ex` is read through
  `LagrangeTestKit.Config.get_env/3`, the kit's own reader (it falls back
  to `Application.get_env/3`), which also lets a test declare repositories
  for itself. `:lagrange_app.test_kit` (`switch.ex`) and `:logger.level`
  (`lagrange_test_kit.ex`) stay as they are; the row is 2.
- Environment variables: `LOOP_REPORT` in `scenario_report.ex` is read
  through `LagrangeTestKit.Env.get/2`, the kit's own reader, with the
  `loop_report:` option as the first source as today. The reader falls
  back to the process environment, so the operator's variable works as
  before, and a test declares it with `with_env` or the `env:` tag
  (`testing/FR-049`) instead of writing the process environment. The other four
  (`LAGRANGE_TEST_FULL_RUN`, `LAGRANGE_TEST_SHARES_ROOT`,
  `LAGRANGE_TEST_SILENCE_MS`, `MIX_TEST_PARTITION`) stay; the row is 4.

Not changed, though a first look suggests it: `gatehouse_openspec`
`env_vars` (D4 removes the read), `lagrange_engine`
`single_impl_behaviours` (task 8.1 inlines the behaviour that has no
seam), and `lagrange_loop` `env_vars` (D4 removes `CLAUDE_CONFIG_DIR`;
at the rebase four names stay, `GATEHOUSE_ACTOR`,
`LAGRANGE_LOOP_DATABASE_URL`, `LAGRANGE_LOOP_RUN` and `PATH`, and the
first row says 4).

Two config keys appeared after approval and are fit the same way as
`lagrange_site`'s: `:lagrange_host.converged_marker` and
`:lagrange_canvas.attribute_prefix` are taken from the app env read whole
(`Application.get_all_env/1` and `Keyword.get/3`), same key, same default.

### D4. The Claude directory has one reader

Four places repeat `CLAUDE_CONFIG_DIR` else `~/.claude`:
`lib/mix/tasks/gatehouse.docs_reads.ex`,
`gatehouse_openspec/.../hooks_check.ex` (`config_dir/0`),
`gatehouse_openspec/.../sessions.ex` (from an environment map) and
`lagrange_loop/.../skills.ex` (`config_dir/0`). They differ in one case:
`hooks_check.ex` treats an empty value as unset, the other three use it as
the directory. `Gatehouse.ClaudeDir.path/1` (`verification/FR-1147`) takes
an environment (the process's by default), reads the variable through
`Gatehouse.Env` (D3) and treats empty as unset. The
only visible change is in the three that used an empty string as a path,
which resolved relative to the working directory; none can be intended.
`gatehouse_openspec` and `lagrange_loop` already depend on `gatehouse`, so
no dependency edge is added.

### D5. `mix gatehouse.limits --diff` lists what a diff made worse

The diff's touched files come from `Gatehouse.Touched.files/1` (the base is
`Gatehouse.Base`, or `--base`). For each package the diff touches, the
command measures the package at HEAD, and at the base from `git archive
BASE -- <package>/lib` extracted into a temporary directory beside the base's
`.gatehouse.exs`, with the same measure code. A row is listed when the head
count is above the row at the base (read from the base's ceiling file;
no file is the row 0) and above the base count. Reading the row at the
base is what makes an edited row useless to a lane: the line stays until
the measure falls. A package absent
at the base is skipped, which is what lets a new package's first row
through (D2). Counted names that carry a path are limited to touched files,
as the step does today (`verification/FR-1092`).

Rejected: reusing the gate step's `warned` result. It lists a package's
old overrun whenever the diff touches the package, which is the noise this
change removes. Rejected: comparing only against the row. A lane that
touches a package over its row and does not grow it would be refused for
the debt it found. Rejected: reading the row at HEAD. It lets a lane clear
a line by editing the row, which the owner's condition (D3) rules out.

### D6. The hand-back refuses growth, not debt

After the trial merge's whole-tree command passes, `Gatehouse.Handback`
runs the D5 command in the same worktree with `--base` set to the ref it
merged. Exit 1 makes the verdict `failed` with the step `limits`
(`coding-loop/FR-208`), so the recorded verdict, the printed message and
the landing's read of the verdict all say the same thing. If the whole-tree
command failed, the limits command does not run: one failure at a time.

This does not contradict `testing/FR-059`, which keeps every gate step
report-only so a reviewer decides about old debt. The hand-back is the end
of a lane, not a gate step; it already refuses on a dirty tree and on a
merge that does not build (`testing/FR-1034`); and it refuses only what
the lane's own diff made worse. Old debt, and a lane that touches a
package without growing it, still hand back. A lane that needs more than
its row has one way out: lower the measure by refactoring. The row is
read at the base (D5), so editing it changes nothing, and there is no
flag that skips the refusal.

### D7. Order, so the landing can go package by package

Group 1 first: the first-row and scoped-write tools, the diff report, the
refusal and the skill text. From then on a lane that grows a limit is
stopped by its own hand-back, so the groups after it cannot be undone by
the next lane. Group 2 (`gatehouse`) and group 3 (`gatehouse_openspec`)
come next because the shared reader (D4) is used by group 3 and by
`lagrange_loop`, and the environment table (`verification/FR-1148`) fixes
the names before the readers move behind it. Groups 4 to 19 are
independent and may land in any order or in parallel lanes; each ends at
`mix gatehouse.limits` listing no complexity row of its package. The only
dependency among them is `lagrange_loop` (group 13) after group 2. Group 20
(`lagrange_canvas`, added at the rebase) is independent too. Group 21
runs the checks over the whole tree and drafts the follow-up changes.

### D8. What this change does not do

- It does not pay down the five first rows (D2), nor the rows D9 holds;
  task 21.2 drafts the changes that do.
- It does not make a complexity step block.
- It does not touch `scenario_links.ex` (528 lines): the row of 1 for
  `gatehouse_openspec` was set with it in.
- It changes no ceiling file by hand: a row falls only through the
  writer, and a first row is written by the tool. No row goes up (D3).

### D9. Drift after approval in the two gate packages is held, not paid here

Between approval and the rebase, lanes grew `gatehouse` and
`gatehouse_openspec` well past their rows (the rebase inventory above).
These rows stay over in this change:

| Package | Row | Measure at the rebase | Row |
|---|---|---|---|
| `gatehouse` | `modules_over_400` | 20 (`Gatehouse.Tests.Lanes` 2294, `Gatehouse.Gates` 1774, ...) | 9 |
| `gatehouse` | `functions_over_40` | 22 (`Lanes.run_lanes/3` 295, ...) | 10 |
| `gatehouse` | `moduledocs_over_15` | 10 | 2 |
| `gatehouse` | `config_keys` | 6 | 2 |
| `gatehouse_openspec` | `modules_over_400` | 3 after task 3.1 | 1 |
| `gatehouse_openspec` | `functions_over_40` | 6 | 3 |
| `gatehouse_openspec` | `moduledocs_over_15` | 6 | 2 |

Why not here: these two packages are what every concurrent lane edits.
Splitting `Gatehouse.Tests.Lanes` and `Gatehouse.Gates` inside a ratchet
clean-up would collide with each of those lanes, the same reason D2 keeps
the loop runner out. Why not raise the rows instead: the owner's
condition (D3) rules out a row moving up or carrying a comment, and an
orchestrator cannot loosen a gate the owner fixed. So the rows stay where
they are, D5 and D6 stop any lane from growing these measures further,
and task 21.2 drafts one change per package that pays them. Every other
package fits under its row by the end of this change.

Rejected: an oracle of "no row of the package" for these two packages. It
cannot be met by the tasks here, and a task whose oracle cannot be met is
never ticked honestly.

## Risks

- **A split changes output.** Mitigated by D1: a characterization test
  first, green on the base, for every function or module without one that
  would fail. The biggest risk is `ash_sync.ex`, whose output is checked
  into specs; task 3.1 pins it with a golden before any move.
- **The shared reader changes an empty `CLAUDE_CONFIG_DIR`** in three
  places. Named in D4 and covered by `verification/FR-1147/S3`.
- **`--diff` costs a base extraction per touched package.** Unmeasured
  (see Measurements); the extraction is of `lib` trees only.
- **The first rows bless large debt.** Said in D2 and queued by task 21.2.
- **The gate packages stay over their rows after this change.** Said in
  D9; held from growing by D6 and queued by task 21.2.
- **A fit that moves a read is not a fit that removes a knob.** For
  `gatehouse` the table, the README and a scan hold the names
  (`verification/FR-1148`); for the five other packages the row itself
  counts a literal read that comes back, and the hand-back refuses it.
- **The owner's condition turns seven small rows into real work.** The
  environment table touches about twenty `gatehouse` files; tasks 2.3 to
  2.5 split it by kind of variable so each lands green alone.
- **Two drafts edit `Gatehouse.Handback`.** D6 keeps the edit small.
