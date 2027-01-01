# Gatehouse usage rules

- Configure gates in `.gatehouse.exs` at the project root; an unknown key
  fails with the known ones listed.
- `mix igniter.install gatehouse` writes `.gatehouse.exs`, aliases `precommit`
  and `prepush` to `gatehouse.run precommit` and `gatehouse.run prepush`, adds
  the merge lines to `.gitattributes` and registers the merge driver. Run
  `mix precommit` before each commit. `mix gatehouse.merge_driver` registers
  the driver in another clone; `mix setup` runs it.
- Before blocking a change, show a harmful defect the current checks miss.
  Prefer prevention by construction or extend the existing owner's check.
  Exercise a failing and a valid example. Scope the step to its inputs,
  report the location and fix, and weigh delay and false alarms against
  the harm. Keep subjective guidance advisory. Test shared logic here
  and only the product-specific wiring in the product.
- Use evidence in the unit a budget counts. A historical size is a
  diagnostic reference. Blocking needs measured harm or a documented
  capacity constraint. Revisit when the workload changes. SkillBudget
  reports description words as advice and keeps router failures separate.
- A check that only advises implements `blocking?/0` returning `false`: its
  findings print and the step passes.
- `mix gatehouse.step NAME [--format json]` runs one step alone for another
  runner: exit 0 when it passes or only reports, 1 when it blocks. Copy that
  runner's config from `deps/gatehouse/priv/runners/` to the project root:
  `lefthook.yml`, `.check.exs` (ex_check) or `.pre-commit-config.yaml`.
- `mix gatehouse.fix` runs each failed step's fix and exits non-zero if one
  failed; a step whose fix is text prints it.
- The shipped `pre-push` hook runs no suite and waits on no `prepush` pass: a
  push to `main` reads the recorded `precommit` pass with `mix gatehouse.passed
  precommit <sha>` (a range that removes a package reads the `prepush` pass)
  and runs `mix gatehouse.openspec.tree_check <sha>`; `mix check` is an
  asynchronous check run after the push, a red one fixed forward. `mix gatehouse.passed prepush <sha>` reads a recorded pass; under `GATEHOUSE_ACTOR=agent` it exits 77 without a `GATEHOUSE_PREPUSH_BY` grant (`gates/FR-1580`). Only `mix gatehouse.run <gate>` records a pass
  (`_build/<gate>.passed`); a product's own `prepush` alias runs the steps and
  records nothing, so `gatehouse.passed prepush` finds no pass. Such
  an alias ends with `gatehouse.passed.record prepush`, which records `HEAD`
  and exits 1 on a dirty tree (`testing/FR-1191`). `Gatehouse.GateAlias.wrap/2`
  appends it: the `mix.exs` loads `deps/gatehouse/priv/mix/gate_alias.exs`
  with `Code.require_file/2` and writes `prepush: Gatehouse.GateAlias.wrap(:prepush,
  [...])` (`testing/FR-1227`). With no pass recorded, `mix gatehouse.passed`
  names an alias that lacks it by its `mix.exs` line (`testing/FR-1226`).
- `mix gatehouse.alias.check` (`Gatehouse.AliasCheck`, the product preset's
  `alias_check` step in `precommit`) fails when such an alias does not end
  with the record: a record before another step, a single task or a
  function alias records no proven tree. The hook's refusal names the same
  missing step (`testing/FR-1286`).
- A ceiling (`<NAME>.ceiling` under the `ceilings: [dir:]` directory, by
  default docs/agents/ceilings of the product) rises only by `mix gatehouse.ceiling.raise NAME
  VALUE --reason TEXT`, run by a person `persons:` of `.gatehouse.exs`
  lists (`verification/FR-1277`). It commits only the ceiling file with
  `Approved-By: person`, `Person:` and `Ceiling-Raise: NAME OLD NEW`; an
  agent or runner actor is refused. The product preset's `ceilings` step
  (`Gatehouse.Ceilings`, a `Gatehouse.Check`) reads the base..HEAD range, not the branch
  name: a raise is allowed only by such a commit the listed person
  authored, at most `NEW`, and changing nothing else, with `persons:` read
  from the base. `readonly` lets that commit's ceiling file through.
- The shipped `pre-commit` hook formats the fully staged Elixir files the
  formatter inputs match and refuses a partly staged one that is not
  formatted; a staged file outside the inputs is committed as staged
  (`verification/FR-1290`). It runs `mix format --no-compile` and names a
  file a plugin it cannot load leaves unformatted. A refusal ends with a
  `fix:` line (`verification/FR-1102`) from `priv/refusal_fixes.tsv`; a new
  refusal key gets a row there. Elixir reads it through
  `Gatehouse.Refusal.fix/1`, `Gatehouse.Refusal.lines/1` and
  `Gatehouse.Refusal.keys/0`, a hook through
  `priv/githooks/fix-line KEY...`.
- One `gatehouse.run` reports every failure with its fix
  (`verification/FR-044`, `FR-045`): a failed step does not stop the run, a
  step whose prerequisite failed is skipped by name, and the run ends with a
  table of steps, results, seconds and fixes. A message names the file and
  line to edit.
- A step marked `diff` reads the changed files (`Gatehouse.ChangedFiles`,
  narrowed by its `paths:` globs) and runs whole when the diff cannot be
  read. `prepush` runs every step whole and skips one that passed on the same
  tree or whose scope ignores the differences (`verification/FR-069`,
  `_build/prepush.passed`).
- The `bookkeeping` merge driver merges `*.ceiling` and baseline `*.tsv` rows
  by key (`verification/FR-050`, `FR-051`): a ceiling row both sides changed
  adds if a count (ours + theirs - base), else takes each field's lower; a
  baseline row conflicts, its marker naming the re-measure command.
- `Gatehouse.MergeDrivers` holds the `tasks` and `regenerate` drivers
  (`coding-loop/FR-358`): `Gatehouse.MergeDrivers.config/1` lists their git
  config and `register/2` writes it; `priv/tasks_merge.exs` calls
  `Gatehouse.MergeDrivers.main/1`, and `Gatehouse.MergeDrivers.tasks/4` is the
  same merge on three texts, keeping a task's ticked side only where the other
  side left it as the base had it. After a merge, a landing calls
  `Gatehouse.MergeDrivers.regenerate/3` on the merged tree to rewrite each
  `merge=regenerate` file from its writer and commit it into the merge. Its
  guards judge the range with those files as main has them, so a branch may
  carry regenerated files, `contract.md` pages among them; an edit beside a
  page's generated region is judged as any other (`landing/FR-017`).
- `mix check` and `mix gatehouse.lanes` hold the machine's heavy-run lock, so
  a second one waits and prints who holds it. Wrap another heavy command in
  `mix gatehouse.heavy -- COMMAND`; a test that builds images or starts
  containers takes `Gatehouse.HeavyRun.turn/2`. It answers `:cancelled`, the
  work not done, once the push gate it runs in is red (`testing/FR-1123`); the
  test fails on it, so it records no pass and the gate names it as not run.
- Stop your own heavy run with `mix gatehouse.heavy cancel ID`, the id
  `enqueue` printed, queued or running (`testing/FR-1354`); never `pkill` or
  `killall` a run by name, which ends other sessions' runs too.
- Holding the machine's turn, a run reads the Docker VM's free disk
  (`Gatehouse.HeavyRun.DockerDisk.free_bytes/0`) and refuses below
  `heavy_run: [docker_free_floor:]`, 3 GB by default; `0` turns it off.
  Below the floor it first prunes stopped containers, the build cache and
  dangling images and reads again (`testing/FR-1377`);
  `heavy_run: [docker_reclaim: false]` refuses without pruning.
- The seat's ceiling is compared with the five-minute load. A queued run the
  load keeps back with a seat free is aged after `heavy: [starve_after_s:]`,
  900 by default, and admitted over the ceiling at twice that
  (`testing/FR-1408`); a queued ticket whose waiters all ended is cancelled
  after `heavy: [abandon_after_s:]`, 300 by default (`testing/FR-1410`).
  Both are read when the run is enqueued; `nil` turns either off.
- The queue stops a run that printed nothing and used no CPU for
  `heavy_run: [hang_minutes:]`, 30 by default, read when it is enqueued; it
  ends 124 and leaves a `heavy_end` event (`testing/FR-1356`). `0` turns the
  check off.
- A run that holds a heavy seat itself (`mix gatehouse.run prepush`,
  `mix test.lanes`) ends itself after `heavy_run: [hold_max_minutes:]`, 180
  by default, or after `hang_minutes` of silence with no CPU: it stops what
  it started, frees the seat, exits 124 and leaves a `heavy_end` event with
  `end: wall_time` or `hung` (`testing/FR-1416`). `0` turns either off.
  `mix gatehouse.heavy status` lists every held seat with its account and
  repo, and a queued run's `waiting:` names the holder (`testing/FR-1414`,
  `FR-1415`); never end another run's holder by hand.
- Every child VM of a gate or lane runs on its seat's share of the cores
  (`testing/FR-1284`): `+S N:N` in `ERL_AFLAGS`, N the online schedulers
  over `GATEHOUSE_SEATS`, over the lane's units, at least 2.
  `Gatehouse.Budget.vm_flags/1` gives the words for a VM another runner
  starts; an operator's `+S` is kept, and `vm_schedulers: :off` in
  `.gatehouse.exs` or `GATEHOUSE_VM_SCHEDULERS=off` leaves `+S` out.
- Every gate run writes `gate_step` and `gate_run` events to
  `gatehouse/events.jsonl` under the common git directory
  (`verification/FR-1127`). Another writer calls
  `Gatehouse.Events.append/4` with a kind and `data` of numbers, booleans
  and keys (`Gatehouse.Events.key/1`; a finding as
  `Gatehouse.Events.signature/1`) and prints an `{:error, line}`; text is
  refused. `Gatehouse.Events.context/2` resolves `GATEHOUSE_*`, the lane
  file at `Gatehouse.Events.lane_file/1` (`mix gatehouse.events context`,
  `Gatehouse.Events.write_context/2`), then git; `Gatehouse.Events.path/1`
  is the file. A reader takes `Gatehouse.Events.read/2`, which skips test
  and excluded events (`verification/FR-1128`); `mix gatehouse.events
  count|exclude|compact|import` counts, excludes by id, folds rows past
  `events: [retain_days:]` into weekly aggregates and imports the older
  ledgers once (`verification/FR-1129`).
- `mix gatehouse.affected` selects tests by the modules they load; a test
  that reads a file at runtime names it in `globals:`.
- A lane table may split an app into partitions and give `:machine_global`
  lanes of its own; a selected test file under no lane fails the step. Up to
  ten failed tests of a red lane rerun alone, flaky if they pass. Seed repeats
  take the files a push changed; `load-sensitive:` marks one that passed
  alone under its seed and fails nothing (`testing/FR-079`).
- A lane table may defer a slow lane (`testing/FR-2082`):
  `def deferred("browser"), do: [touch: ["assets/**"]]` and `nil` for every
  other name. A run compared with a base starts the lane only when the diff
  changes a file of `touch:` or one its tests reach; otherwise it prints
  `lane browser deferred: ...` and the step's summary row names the lane. A
  run without a base, as the nightly on `main`, and `GATEHOUSE_DEFERRED=run`
  run every lane; `--files` runs what it names. Name a touch glob outside
  the tests' closures in `globals:` too, so a change there also selects them.
- List the shipped source rules (`Gatehouse.SourceRules.AshWay` and the
  others) among your rule modules and configure them under `source_rules:`;
  a file a rule permits goes in a row of the `seams:` file, with its reason,
  not in a local copy of the rule.
- A web product lists `Gatehouse.SourceRules.BespokeDate` to keep
  `Calendar.strftime(` out of its `*_web` apps' `lib/`
  (`source_rules: [bespoke_date: [sources:]]` overrides the globs).
- An Ash product lists `Gatehouse.SourceRules.DbInLoop` to keep database
  work in the database (`testing/FR-12194`). `db_in_loop` names an `Ash`
  read or write, a `Repo` call, a call to a module of
  `source_rules: [db_in_loop: [modules: [MyApp.Ledgers]]]` or a call to a
  function of the same file that makes one, inside an `Enum.map`, `each`,
  `reduce`, `flat_map`, `filter` (and kin) callback or a `for` body.
  `filter_after_read` names an `Enum.filter`, `reject`, `find`, `sum`,
  `reduce`, `count` (and kin) over a variable the same function bound from
  such a call, by `=` or `<-`. A file a rule permits goes in its `seams:`
  row with its reason; `db_in_loop: [baseline: "db_in_loop.tsv"]` counts the
  hits that exist today as `<rule>\t<path>\t<count>` rows, so only new code
  is refused: a file over its row, or with none, fails, and a row above its
  count, or with no hit, asks to be lowered or dropped. A row only falls.
- A product with a declared form for a kind of module lists
  `Gatehouse.SourceRules.Families` and its `families:`: a new module of a
  family fails unless it carries
  `@moduledoc manual_exit: [family: NAME, reason: "..."]`, a module the base
  holds passes, and a family's `ceiling:` file is raised by a person's commit
  alone. The module's doc shows the row. `lines:` in `mix gatehouse.lane.report`
  and at the start of a gate run gives the `lib` and `test` lines per ticked
  task and refuses nothing.
- An Ash and Phoenix product lists `Gatehouse.SourceRules.UiReachability`
  with `source_rules: [ui_reachability: [routers: [MyAppWeb.Router]]]`:
  each action is called from a screen or listed, each LiveView route is
  reachable, each task is listed. A screen derived from an `sdui` UI
  declaration reaches its actions and route by construction; the rest goes
  in rows `<target> | <kind> | <proof> | <reason>` under `exemptions:`
  (`config/ui_reachability/*.txt`). `navigation:`, `release:`, `excluded:`
  and `app:` set the rest (`verification/FR-9162`).
- `kit: [paths:]` names the kit modules' globs: `mix gatehouse.kit` prints
  each module's components and purpose, and `{:kit, Gatehouse.Kit}` in
  `gates:` fails a kit module whose `@moduledoc` states none.
- `:source_rules` runs the rule modules `source_rules: [modules:]` names and
  skips the paths matching its `exclude:` regexes; with no `modules:` it runs
  no rule, and a rule module is adopted by listing it.
- `:ash_codegen` belongs in `precommit`, with each project that owns
  migrations under `ash_codegen: [projects: [{dir, app | [app]}]]`. A
  project's domains are its apps' `ash_domains` less any another project also
  names; `Gatehouse.AshCodegen.projects/1` and `Gatehouse.AshCodegen.domains/1` read
  them.
  Its `scope: "ash_codegen"` asks `planner:` with the changed paths, which
  answers with the project dirs to check; the default planner checks them all.
- `:prompt_names` (`mix gatehouse.prompt_names` alone) fails when a
  shipped prompt, usage rule or installer text names a mix task the
  workspace does not define or a repository path that does not exist. A
  person adds an exception under `prompt_names: [allow: [{name, reason}]]`.
- `:usage_rules` belongs in both gates of a project whose `mix.exs` has a
  `usage_rules:` config and the `usage_rules` dependency. It runs
  `mix usage_rules.sync --check` in `dev`, and `mix usage_rules.sync --yes` fixes it.
- In a keyword `gates:` list, run an existing product Mix task directly, e.g.
  `{:catalog, {:mix, ["catalog.check", "--strict"]}, needs: ["compile"], paths: ["priv/catalog/**", "lib/mix/tasks/catalog.check.ex"]}`.
  Each string is one argument. Include all inputs before narrowing `paths:`.
  Leave it unset for whole-tree checks. Run `mix gatehouse.step catalog` to isolate a failure.
- `:sobelow` belongs in both gates: it scans the Mix projects under the globs
  of `sobelow: [projects:]` from the root, so `:sobelow` must be in the root's
  dependencies or an umbrella app's. On a diff it scans only the changed
  projects, up to `sobelow: [precommit_cap:]` (4; `0` defers all), and warns
  above it, leaving them to `prepush`, which scans every project. A reviewed false positive gets a row in
  that project's `.sobelow-skips.tsv`: check, file, the flagged line's trimmed
  text and a reason. `mix gatehouse.sobelow.migrate` moves an old
  `.sobelow-skips` there.
- `mix gatehouse.brief <Context>` prints what to know before editing a
  context; `brief: [trees: [{app, lib}], tests: dir]` says where contexts
  live, and `contexts:` and `namespace:` default to `graph:`'s. `contexts:`
  under either section is a file or the declaration itself.
  `mix gatehouse.brief --change <id>` starts a lane: the briefs of the
  contexts the change's `tasks.md` and proposal Impact name, the rule
  paragraphs of the docs whose front matter `paths:` hold their files, and
  the gate verdict format (`Gatehouse.Brief.Change.text/2`).
- `mix lagrange.maintain` proposes ratchet, in-range dependency and
  dead-function updates as one commit per step on a new local branch
  `maintenance/<date>`, leaves out a step its `gate:` fails and never pushes;
  `--json` prints the summary. Gatehouse ships no schedule: the product picks
  when to run it (a local scheduled task, a cloud routine or a CI job) and
  names its steps under `maintain: [steps:, gate:, fix:]`. A `mix deps.*`
  step is left out while `deps` or `_build` is a symlink: give the checkout
  its own copy.
- `mix gatehouse.handback [--base REF]` ends a lane: it refuses uncommitted
  or untracked work, merges the base into a throwaway worktree of the
  lane's head, runs `mix gatehouse.run prepush --json` there and records
  the verdict. `Gatehouse.Handback.run/2` is the same as a function.
  A lane ends its own work with `mix gatehouse.handback --quick` (`gates/FR-2003`): compile with
  warnings as errors, format, Credo and the steps `handback: [quick: [STEP]]` names, over the files
  it changed, in its own tree and with no verdict. Exit 1 is a finding, 75 `not checked`. `--tests`
  adds the test files its ticked tasks name.
  With `handback: [host:, path:, remote:]` in `.gatehouse.exs` it runs
  only `mix gatehouse.run precommit --all --json` there (`fast:` replaces
  it), then `lagrange-prepush BRANCH SHA` on the host over ssh, waits for
  it and imports the pass; a host it cannot reach, or a mirror without
  the commit, records `pending-heavy` and prints the commands that finish.
  Verdicts live in `Gatehouse.Verdicts`, one JSON line per verdict keyed
  by the tree hash it judged under the common git directory:
  `Gatehouse.Verdicts.record/2` appends, `Gatehouse.Verdicts.fetch/3`
  reads a tree's last verdict when its `inputs` digest matches the reader's
  (`gates/FR-1594`), `Gatehouse.Verdicts.all/1` every row and
  `Gatehouse.Verdicts.path/1` the file for a reader outside Elixir.
- A prepush verdict published by tree (`testing/FR-2078`) is a
  `Gatehouse.Verdict`: `Gatehouse.Verdict.lookup/3` fetches the one a
  remote holds for a tree, `Gatehouse.Verdict.failed/1` names its steps
  that did not pass.
- A lane's hand-back report is `lagrange/handback.json` under the
  worktree's own git directory, `Gatehouse.LaneReport.path/1`, outside
  every commit (`coding-loop/FR-153`). `Gatehouse.LaneReport.write/2`
  recomputes its git and verdict fields, keeps its notes and merges the
  fields it is given (the task and id fields an extension adds);
  `Gatehouse.LaneReport.read/1` reads it, `Gatehouse.LaneReport.describe/1`
  renders it for a person, and `mix gatehouse.lane.note KIND TEXT [--lane
  PATH]` (`Gatehouse.LaneReport.note/3`, KIND one of
  `Gatehouse.LaneReport.kinds/0`) appends a note at once.
- For independent work during a local precommit, run
  `MIX_ENV=test mix gatehouse.quiet precommit --detach` once. Leave this
  tree unchanged, or add `--snapshot` to work on other files here during
  the check. Keep dependencies fixed. Run the printed wait command
  with the same environment. A changed tree needs fresh proof.
  Submission is pending. Only a matching green result counts. Exit 75
  gives no proof. A running job keeps its id. Leave hook and loop gates
  to their owners.
- `machine slots: NAME waits` means the test child is queued across
  runners (`testing/FR-9180`). Keep the job, inspect
  `mix gatehouse.heavy status`, and continue independent work elsewhere
  until the job finishes. A second run adds contention. Collect the
  original exit status before claiming a pass.
- With a `handback: [host:]`, a plain `mix precommit` that waited `tests:
  [offload_wait:]` seconds (60) for a gate slot, or meets a one-minute load
  above the cores, runs on the host's `lagrange-lane-gate` on its exact
  working tree and records the host's pass as the tree's verdict; a busy or
  silent host leaves it waiting locally after one line.
  `GATEHOUSE_LOCAL_ONLY=1` keeps it local.
- `mix gatehouse.brief --codemap` and `--gates` print the codemap's and the
  gate tables, generated on demand and never committed; edit a package's
  `mix.exs` description or a context's `@moduledoc`, not a row.
- `:"deps.audit"` belongs in `prepush`: it runs `mix hex.audit` and `mix
  deps.audit` (add `mix_audit`), and fails on a finding `deps.accepted` does
  not name. Clear an advisory with an in-range `mix deps.update`; accept one
  only with a row and its reason, and remove a row once it matches nothing.
- `:registries` fails on an Oban queue, config key, env var or test
  subject declared and never used, or used and never declared. In a
  product, name its env template in `registries: [env: [template:]]` and
  CI-only variables in `ci_env:`; list readers other than `Application`
  in `config: [readers:]`. Run `mix gatehouse.registries --write` once to
  baseline what exists, then fix rows rather than add them.
- A public function the diff adds with no caller in `lib/` outside its module
  fails the `new_exports` source rule: make it `defp`, add `@doc false`, or
  name it in the package's usage rules. List behaviours a framework calls by
  name under `package_surface: [callbacks: [...]]`.
- `mix gatehouse.tier --ceiling <file>` holds a product's references to
  internal framework modules under a committed count. Its parts are
  `Gatehouse.Tier.framework/1` (each framework module's tier),
  `Gatehouse.Tier.references/2` (the product files naming internal ones)
  and `Gatehouse.Tier.verdict/3`. A keyword `gates:` entry `:tier` runs it
  on `openspec/internal-framework-references.ceiling`. A module is public
  or extension only by `@moduledoc tier: :public` or `tier: :extension`;
  `mix gatehouse.tier --surface` prints them by package.
- `mix gatehouse.connection --ceiling <file>` holds the framework keys a
  product's config files set under a committed count. A framework key is a
  root key of a `config` call on an app that holds an `api.snapshot`, or a key
  that names a framework module under any other app. A keyword `gates:` entry
  `:connection` runs it on `connection.ceiling`; it belongs in `prepush`.
- The coverage map (`testing/FR-1381`) records which repository modules
  each test file ran. `Gatehouse.Tests.Coverage.new/1`,
  `Gatehouse.Tests.Coverage.step/3`, `Gatehouse.Tests.Coverage.part/1` and
  `Gatehouse.Tests.Coverage.merge/1` attribute cover readings to test files;
  `Gatehouse.Tests.Coverage.publish/3` writes the merged map as the one
  commit under `refs/gatehouse/coverage`, and
  `Gatehouse.Tests.Coverage.read/1` reads it back or names why it cannot.
  `mix gatehouse.coverage.record [--publish]` runs every lane with
  `GATEHOUSE_COVERAGE_DIR` set and merges the parts. It runs the full suite,
  so a lane or agent cannot run it.
- `mix gatehouse.reach --against-runs --write` holds the node closure of
  each test file against that map (`testing/FR-12206`). A module it lacks and
  that runs again with the file alone becomes a row of `tests:
  [recorded_links:]`, and the closure takes each row as a link. Delete a row
  the task prints as one to delete. The map counts modules: when the closure
  holds some functions of a module and a call trace shows others, add the row
  by hand.
- `Gatehouse.Tests.Golden.check/3` compares a `path => contents` map with a
  file recorded under a directory, for a generator's output or a route table.
  `GOLDEN_RECORD=1` records it.
- Tag a test `tmp_dir: Gatehouse.Tests.TmpDir.run()` rather than
  `:tmp_dir` when two runs of its suite can share one checkout:
  `Gatehouse.Tests.TmpDir.run/0` puts the test's directory under
  `run-<os pid>`, removes it when the suite ends, and removes the
  directories of runs no longer alive.
- A test that starts a child `mix` or `elixir` with `System.cmd/3` passes
  `env: Gatehouse.Tests.ChildEnv.env([...])`, written in the call: it
  clears `LAGRANGE_GATE`, `LAGRANGE_TEST_KIT_MOUNT`, `GATEHOUSE_TEST_PASSES`
  and `MIX_TEST_PARTITION`, then the caller's pairs win. A product's source
  rule can refuse a bare child run.
- `mix gatehouse.flake PATH[:LINE] [--repeat N] [--load K]` runs a test file
  or one test N times (default 20) under fresh seeds beside K busy OS
  processes per online scheduler (default 2), and prints each failing run's
  seed and test. `Gatehouse.Tests.Load.run/2` is its library form.
- `mix gatehouse.migration_report --base REF [--files GLOB] [--out PATH]` measures the test files a diff
  changes, adds or removes, on the base and the tip tree: lines, tests, assertion lines, median seconds
  of three runs, failed runs and surviving mutants. It writes `migration.report` and exits 1 naming each
  file that is more than 5 percent slower, failed in a run, or lets more mutants survive. A change with
  `migration: tests` lands only with the report's hash in a `Migration-Report:` trailer of its last
  commit. (check: mix gatehouse.migration_report)
- Commit an empty `openspec/lessons.tsv` with `openspec/lessons.tsv
  merge=union` in `.gitattributes` to keep lessons (`verification/FR-1013`):
  each failed gate step then appends, through `Gatehouse.Lessons.record/3`,
  a scrubbed row to the checkout's journal, `Gatehouse.Lessons.journal/2`.
  Another recorder appends a row with `Gatehouse.Lessons.note/5`; `Gatehouse.Lessons.read/1`,
  `Gatehouse.Lessons.ledger/1`, `Gatehouse.Lessons.enabled?/1`,
  `Gatehouse.Lessons.scrub/2`, `Gatehouse.Lessons.line/6`,
  `Gatehouse.Lessons.write/2` and `Gatehouse.Lessons.guard/2` read and
  append the rows of either file.
- A rows file's declared row is tested over fixture files with
  `Gatehouse.SourceRules.Declared.findings/3` (root, rows file, row name);
  `Gatehouse.SourceRules.Declared.row/2` builds the rule one row declares.
