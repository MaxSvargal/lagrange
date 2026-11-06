## Context

Related changes, and what each leaves to this one:

- `budget-the-ratchets-with-headroom` (approved) owns the rules this
  change works under: a limit row carries a band and falls only past two
  bands (`verification/FR-1090`); a gate step answers only for the limits
  its diff touched (`verification/FR-1092`); a raised row ends in
  `# change: <id>` and `mix openspec.check` fails when that change's
  design does not name the row's file or key (`verification/FR-1093`); an
  overflow is `warned`, never a failure (`testing/FR-059`). It says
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
| `gatehouse` | `env_vars` 12 over 2 | raise (D3), reader for one name (D4) |
| `gatehouse_openspec` | `modules_over_400` 2 over 1 (`ash_sync.ex` 624, `scenario_links.ex` 528); `env_vars` 1 over 0 | split `ash_sync.ex`; shared reader (D4) |
| `lagrange_admin_kit` | `moduledocs_over_15` 4 over 3 | trim one moduledoc |
| `lagrange_ai` | `functions_over_40` 2 over 1 | split one function |
| `lagrange_app` | `functions_over_40` 5 over 4 (`Probe`) | split one function |
| `lagrange_billing` | no row; `modules_over_400` 2 (`Subscriptions` 1069, `Billing` 534) | first row (D2) |
| `lagrange_engine` | `config_keys` 1 over 0; `single_impl_behaviours` 9 over 8 | raise the key (D3); inline one behaviour |
| `lagrange_gen` | `functions_over_40` 11 over 7; `config_keys` 1 over 0 | split four functions; raise (D3) |
| `lagrange_host` | every row 0: `modules_over_400` 1, `functions_over_40` 6, `moduledocs_over_15` 5, `env_vars` 2 | split, trim; raise `env_vars` (D3) |
| `lagrange_hosting` | no row; modules 13, functions 7, moduledocs 74, config keys 2, behaviours 1 | first row (D2) |
| `lagrange_kernel` | `functions_over_40` 4 over 1 | split three functions |
| `lagrange_loop` | no row; modules 3 (`Runner` 1553), functions 20, moduledocs 4, env vars 2 | shared reader (D4), then first row (D2) |
| `lagrange_model_access` | `functions_over_40` 4 over 2; `moduledocs_over_15` 11 over 9 | split two, trim two |
| `lagrange_site` | `modules_over_400` 2 over 0 (both 401 lines); `config_keys` 1 over 0 | trim two lines; raise (D3) |
| `lagrange_storage` | no row; modules 6 (`Objects` 963), functions 1, moduledocs 13 | first row (D2) |
| `lagrange_test_kit` | functions 3 over 2, moduledocs 2 over 1, config keys 3 over 2, env vars 5 over 4 | split one, trim one; raise two (D3) |
| `lagrange_web_kit` | functions 10 over 8; moduledocs 53 over 48 | split two, trim five |
| `live_optimistic` | no row; `moduledocs_over_15` 1 | first row (D2) |

Against `main` (snapshot at the same base) the lane added to these
measures: `gatehouse` env vars 9 to 12 and `gatehouse_openspec` modules 1
to 2 and env vars 0 to 1; `lagrange_engine` one function over 40;
`lagrange_host` one function; `lagrange_loop` functions 11 to 20,
moduledocs 1 to 4, modules 1 to 3, env vars 1 to 2; `lagrange_kernel`
two moduledocs. The rest is debt `main` already held.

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
- **A row falls only through the writer.** After a group, `mix
  gatehouse.complexity --write --package DIR` lowers the row by the band
  rule of `verification/FR-1090`. A row is never edited by hand to a lower
  value than the writer gives.
- **Done means** `mix gatehouse.limits` lists no complexity row of the
  package, the package's tests and `mix precommit` pass, and the group's
  commits touch only that package and the files its task names.

Rejected: raising a row to the current measure everywhere. It would make
the report quiet and say nothing about whether the code fits; D3 raises
only where the measure counts something the package cannot shed.

### D2. A first row blesses the measure, and says so

A package with no `complexity.ceiling` gets one from `mix gatehouse.complexity
--write --package DIR` (`verification/FR-1145`, `FR-1146`), as the rule for
a new package says: one row per measure at the current value, no tail.
This is not hand-editing and not a raise (`verification/FR-1093`: a new
row needs no tail). It is also not a pay-down. The five packages are:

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
task 20.2; folding them in here would put a rewrite of the loop runner
inside a ratchet clean-up.

### D3. Seven rows are wrong by design; each is raised once, with a reason

A row is raised only when the counted thing is a name the package must
read and cannot read through another package it already depends on. Each
raise ends in `# change: fit-every-package-under-its-complexity-ceiling`.
The measure counts distinct names, so each line below is one name. A name
is kept unless a line says dropped; **no name is dropped**, so this change
adds no requirement that changes a knob's behaviour. Dropping one later
needs its own requirement and scenario (`verification/FR-1148`).

**`packages/gatehouse/complexity.ceiling`, `env_vars` 2 to 12.** The
twelve names, where each is read, who sets it, and the decision:

| Name | Read in | Set by | Decision and reason |
|---|---|---|---|
| `CLAUDE_CONFIG_DIR` | `lib/mix/tasks/gatehouse.docs_reads.ex`, moving to `Gatehouse.ClaudeDir` (D4) | Claude Code, the operator | keep: Claude Code's own variable; the transcripts' location |
| `ELIXIR_ERL_OPTIONS` | `lib/gatehouse/deps_audit.ex` | Elixir, the operator | keep: read to append `-kernel standard_io_encoding unicode` for the `mix hex.audit` child VM; dropping it would lose the operator's own flags |
| `GATEHOUSE_ACTOR` | `lib/gatehouse/actor.ex` | the session | keep: names who is acting, which the approval rules of the `verification` specs read |
| `GATEHOUSE_HEAP_CAP` | `lib/gatehouse/capped.ex` | the operator | keep: documented in `packages/gatehouse/CHANGELOG.md`; a machine's limit, not a project's |
| `GATEHOUSE_KEEP_GOING` | `lib/gatehouse/tests/lanes.ex` | the operator, tier preflight | keep: named by `speed-up-the-dev-loop`; the `keep_going:` option is the other way in, but a `mix` alias cannot pass options |
| `GATEHOUSE_LANE_RSS_CAP` | `lib/gatehouse/tests/watch.ex` | the operator | keep: named in `openspec/specs/testing/spec.md` and the CHANGELOG |
| `GATEHOUSE_LOOP` | `lib/gatehouse/bookkeeping/lower.ex`, `lib/gatehouse/events/context.ex` | the loop runner | keep: marks a loop session so the lowering and the event context know it |
| `GATEHOUSE_MEM_RESERVE` | `lib/gatehouse/budget.ex` | the operator | keep: documented in the module's `@doc` and in `keep-lanes-from-filling-the-disk`; a machine's limit |
| `GATEHOUSE_MUTANT_CATCH` | read in `lib/gatehouse/mutation/catch.ex`, set in `lib/gatehouse/mutation/runner.ex` | the gate itself | keep: the channel from a mutation run to the child test VM it starts; an argument cannot reach a VM `mix test` starts |
| `GATEHOUSE_TEST_PASSES` | `lib/gatehouse/tests/recorder.ex`, `risk.ex`, `lanes.ex` | the gate itself | keep: the same channel for the recorded passes |
| `GOLDEN_RECORD` | `lib/gatehouse/tests/golden.ex` | the developer | keep: documented in `packages/gatehouse/usage-rules.md` |
| `XDG_STATE_HOME` | `lib/gatehouse/heavy_run.ex` | the OS, the operator | keep: the XDG base-directory standard; tests override it |

Rejected: one variable (`GATEHOUSE_CAPS="heap=...,rss=...,reserve=..."`)
for the three caps. It renames three documented knobs (a behaviour
change), and a committed `.gatehouse.exs` cannot hold a machine's limit.
Rejected: replacing the two channel variables by a file path argument,
for the reason in their rows. `verification/FR-1148` lists all twelve in
the README so a thirteenth cannot arrive unseen.

**`packages/lagrange_engine/complexity.ceiling`, `config_keys` 0 to 1:
`app.ash_domains`.** `mix lagrange.engine.lint.examples` enumerates a
host application's Ash domains, which only that application's config
holds. The shared reader, `Lagrange.Config.ash_domains/1`, lives in
`lagrange_kernel`, which `packages/lagrange_engine/mix.exs` declares
`only: :test, optional: true`, so a `lib` task cannot call it. Kept.

**`packages/lagrange_gen/complexity.ceiling`, `config_keys` 0 to 1:
`app.lagrange_encapsulates`.** The encapsulation check reads the key a
generated application sets to list the libraries it hides. It is the
feature's own key. Kept.

**`packages/lagrange_host/complexity.ceiling`, `env_vars` 0 to 2:
`LAGRANGE_PATH`, `LAGRANGE_SERVICES_FILE`.** `LAGRANGE_PATH` names the
framework checkout whose `services.env` the host tasks hand to the
playbook (default `deps/lagrange`), read in `lib/lagrange_host.ex`;
`LAGRANGE_SERVICES_FILE` names the framework's pins file the outdated check
reads (default `deps/lagrange/services.env`), read in
`lib/lagrange_host/services_outdated.ex`. Both are operator inputs of a
deploy tool run from a shell. Both kept. (The zero row was written when
the package held no source.)

**`packages/lagrange_site/complexity.ceiling`, `config_keys` 0 to 1:
`:lagrange_site.robots_agent`.** The documented key that sets the robots
user-agent token (`LagrangeSite.Robots.agent/0`), with a default. Kept.

**`packages/lagrange_test_kit/complexity.ceiling`, `config_keys` 2 to 3
and `env_vars` 4 to 5.**

- Config keys, all kept: `:lagrange_app.test_kit` (the switch the kit
  checks in `switch.ex`), `:logger.level` (re-applied in
  `lagrange_test_kit.ex` after `--no-start` stopped Logger) and `app.ecto_repos` (the kit enumerates an
  app's repositories in `queries.ex`).
- Environment variables, all kept: `LAGRANGE_TEST_FULL_RUN` (`idle_db.ex`),
  `LAGRANGE_TEST_SHARES_ROOT` (`shares.ex`), `LAGRANGE_TEST_SILENCE_MS`
  (`watchdog.ex`), `LOOP_REPORT` (`scenario_report.ex`, with a
  `loop_report:` option as the other way in) and `MIX_TEST_PARTITION`
  (Mix's own, `watchdog.ex` and `idle_db.ex`). Each is a test-run knob of
  the kit that its callers set from a shell or a CI job.

Not raised, though a first look suggests it: `gatehouse_openspec`
`env_vars` (D4 removes the read), `lagrange_engine`
`single_impl_behaviours` (task 8.1 inlines the behaviour that has no
seam), and `lagrange_loop` `env_vars` (D4, then `LAGRANGE_LOOP_DATABASE_URL`
is the one name and the first row says 1).

### D4. The Claude directory has one reader

Four places repeat `CLAUDE_CONFIG_DIR` else `~/.claude`:
`lib/mix/tasks/gatehouse.docs_reads.ex`,
`gatehouse_openspec/.../hooks_check.ex` (`config_dir/0`),
`gatehouse_openspec/.../sessions.ex` (from an environment map) and
`lagrange_loop/.../skills.ex` (`config_dir/0`). They differ in one case:
`hooks_check.ex` treats an empty value as unset, the other three use it as
the directory. `Gatehouse.ClaudeDir.path/1` (`verification/FR-1147`) takes
an environment (the process's by default) and treats empty as unset. The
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
count is above the row at HEAD (read from the working file, so a raise
with a tail counts as the row) and above the base count. A package absent
at the base is skipped, which is what lets a new package's first row
through (D2). Counted names that carry a path are limited to touched files,
as the step does today (`verification/FR-1092`).

Rejected: reusing the gate step's `warned` result. It lists a package's
old overrun whenever the diff touches the package, which is the noise this
change removes. Rejected: comparing only against the row. A lane that
touches a package over its row and does not grow it would be refused for
the debt it found.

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
its row has the second way out: it decides the raise in its own change's
`design.md` and ends the row with `# change: <id>`; the reviewer reads the
decision with the rest of the change, and `mix openspec.check` fails a tail
whose design does not name the row (`verification/FR-1093`). There is no
flag that skips the refusal.

### D7. Order, so the landing can go package by package

Group 1 first: the first-row and scoped-write tools, the diff report, the
refusal and the skill text. From then on a lane that grows a limit is
stopped by its own hand-back, so the groups after it cannot be undone by
the next lane. Group 2 (`gatehouse`) and group 3 (`gatehouse_openspec`)
come next because the shared reader (D4) is used by group 3 and by
`lagrange_loop`, and the README table (`verification/FR-1148`) fixes the
twelve names before group 2 raises their row. Groups 4 to 19 are
independent and may land in any order or in parallel lanes; each ends at
`mix gatehouse.limits` listing no complexity row of its package. The only
dependency among them is `lagrange_loop` (group 13) after group 2. Group 20
runs the checks over the whole tree and drafts the follow-up changes.

### D8. What this change does not do

- It does not pay down the five first rows (D2); task 20.2 drafts the
  changes that do.
- It does not make a complexity step block.
- It does not touch `scenario_links.ex` (528 lines): the row of 1 for
  `gatehouse_openspec` was set with it in.
- It does not change a ceiling file by hand except to raise the seven rows
  of D3; everything else is the writer's.

## Risks

- **A split changes output.** Mitigated by D1: a characterization test
  first, green on the base, for every function or module without one that
  would fail. The biggest risk is `ash_sync.ex`, whose output is checked
  into specs; task 3.1 pins it with a golden before any move.
- **The shared reader changes an empty `CLAUDE_CONFIG_DIR`** in three
  places. Named in D4 and covered by `verification/FR-1147/S3`.
- **`--diff` costs a base extraction per touched package.** Unmeasured
  (see Measurements); the extraction is of `lib` trees only.
- **The first rows bless large debt.** Said in D2 and queued by task 20.2.
- **Two drafts edit `Gatehouse.Handback`.** D6 keeps the edit small.
