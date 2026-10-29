# Gates

The steps are the aliases in `mix.exs`; this page is why they sit where they do.

## Tiers

| Tier | Runs | What |
|---|---|---|
| T0 | every iteration | `mix precommit`, `mix openspec.ash.sync --check` |
| T1 | every iteration | tests scoped to touched domains, properties at low `max_runs` |
| — | on demand | `mix mutate`, fault injection on the logic authored; never in a gate (`testing.md`) |
| T2 | per change | tenancy + policy matrices, `mix ash.codegen --check`, contract snapshots, browser journeys for the flows the change touches |
| T3 | per change | `mix openspec.ash.verify --strict`; LLM evaluator on prose residue only |
| T4 | pre-merge | trial merge with main, re-run T2 |
| — | nightly | full properties, fuzzing, chaos, soak |
| — | weekly | fault-injection audit, escape rate, judge calibration |

Compiler warnings fail. An unexpected migration is a spec
violation.

## Which gate runs what

`Ops.Gates` (`ops/lib/gates.ex`) names each step's prerequisites, scope and
fix. `mix gates.check --write` generates the table below; `mix gates.check`
fails on a difference or a step with no fix.

<!-- gates:start -->
`mix precommit`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `compile` | compiles with warnings as errors | whole |  |  | edit the file and line the compiler above |
| `deps.unlock` | no unused entry in mix.lock | whole |  |  | run `mix deps.unlock --unused`; `mix fix` runs it |
| `format` | the formatter would change nothing | diff |  |  | run `mix format`; `mix fix` runs it |
| `source_rules` | the rules about source text (`testing/FR-026`) | diff | `compile` | security | edit each file:line above, or permit it in its rule |
| `shellcheck` | shell scripts pass shellcheck at warning severity | diff |  |  | edit each file:line shellcheck printed above |
| `ansible_lint` | the Ansible tree passes ansible-lint, production profile | diff |  |  | edit each file:line above |
| `package_tests` | a framework package's tests stay standalone, keyed and unhurried; overflow is reported (`testing/FR-006` to `FR-010`) | diff |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `quarantine` | quarantine tags are owned and dated; the cap is reported (`testing/FR-050`) | whole |  |  | edit fix the test above, drop its tag |
| `codemap` | the codemap's table matches the packages and contexts (`testing/FR-301`) | diff |  |  | run `mix gatehouse.codemap --write`; `mix fix` runs it |
| `gate_answers` | test gate answers are declared, via the kit (`testing/FR-034`) | diff |  |  | edit each file:line above: a declared action, `refuses: true` or answer/3 |
| `test_put_env` | a test declares its config and OS env, never `put_env` (`testing/FR-039`, `FR-049`) | diff |  |  | edit each file:line above: a `config:` tag or with_config/2; an `env:` tag or with_env/1 |
| `boundary.packages` | each package compiles with warnings as errors, and every project runs the boundary compiler (`verification/FR-089`, `FR-090`) | diff | `compile` |  | edit the module above: put it in a boundary, or give the project an exemption row |
| `package_surface` | stale API/DSL docs fail; unused exports/options, data logic, env reads, kit calls reported (`platform/FR-040`..`FR-042`, `FR-061`, `FR-063`, `testing/FR-055`) | diff |  |  | edit the export, option or read above: use, hide or delete it |
| `complexity` | each package's size, config reads and lone behaviours under their ceilings; overflow is reported | diff |  |  | edit the files above only if you want a measure lower; `mix gatehouse.complexity --write` lowers rows |
| `deprecations` | deprecations past their removal date, or with none, are reported (`testing/FR-300`) | diff |  |  | edit remove the deprecated function above, or give its message a removal date |
| `registries` | every declared queue, config key, env var and test subject is used, and every used one declared | diff |  |  | edit the declaration or use above: delete the dead one or declare the missing one; `mix gatehouse.registries --write` drops stale baseline rows |
| `rule_tests` | tests enforcing a declaration rule from outside are reported (`testing/FR-085`) | diff |  |  | edit the rule above: move it into its DSL's verifier, or its row in ops/baselines/rule_tests.tsv |
| `ash_codegen` | touched projects' snapshots and migrations match their resources (`platform/FR-047`) | diff | `compile` |  | edit the resource above, or run `mix ash.codegen <name>` with the project's domains and paths |

`mix prepush`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `compile` | compiles with warnings as errors | whole |  |  | edit the file and line the compiler above |
| `packages compile alone` | kernel packages compile alone, and the starter product installs, boots and runs (`agents/FR-440`, `platform/FR-004`, `platform/FR-065`, `platform/FR-076`) | whole |  |  | edit the package file and line the compiler above |
| `deps.unlock` | no unused entry in mix.lock | whole |  |  | run `mix deps.unlock --unused` |
| `format` | the formatter would change nothing | whole |  |  | run `mix format` |
| `source_rules` | the rules about source text (`testing/FR-026`) | whole | `compile` | security | edit each file:line above, or permit it in its rule |
| `shellcheck` | shell scripts pass shellcheck at warning severity | whole |  |  | edit each file:line shellcheck printed above |
| `ansible_lint` | the Ansible tree passes ansible-lint, production profile | whole |  |  | edit each file:line above |
| `package_tests` | a framework package's tests stay standalone, keyed and unhurried; overflow is reported (`testing/FR-006` to `FR-010`) | whole |  |  | edit each file:line above; a reported ceiling overflow needs no edit |
| `quarantine` | quarantine tags are owned and dated; the cap is reported (`testing/FR-050`) | whole |  |  | edit fix the test above, drop its tag |
| `codemap` | the codemap's table matches the packages and contexts (`testing/FR-301`) | whole |  |  | run `mix gatehouse.codemap --write` |
| `gate_answers` | test gate answers are declared, via the kit (`testing/FR-034`) | whole |  |  | edit each file:line above: a declared action, `refuses: true` or answer/3 |
| `test_put_env` | a test declares its config and OS env, never `put_env` (`testing/FR-039`, `FR-049`) | whole |  |  | edit each file:line above: a `config:` tag or with_config/2; an `env:` tag or with_env/1 |
| `layers` | wrong-way layer refs past the ceiling fail; new compile-time edges reported (`platform/FR-025`, `FR-046`, `FR-064`) | whole | `compile` |  | edit the reference above: name a lower layer's public module |
| `boundary.packages` | each package compiles with warnings as errors, and every project runs the boundary compiler (`verification/FR-089`, `FR-090`) | whole | `compile` |  | edit the module above: put it in a boundary, or give the project an exemption row |
| `package_surface` | stale API/DSL docs fail; unused exports/options, data logic, env reads, kit calls reported (`platform/FR-040`..`FR-042`, `FR-061`, `FR-063`, `testing/FR-055`) | whole |  |  | edit the export, option or read above: use, hide or delete it |
| `complexity` | each package's size, config reads and lone behaviours under their ceilings; overflow is reported | whole |  |  | edit the files above only if you want a measure lower; `mix gatehouse.complexity --write` lowers rows |
| `deprecations` | deprecations more than 30 days past their removal date fail (`testing/FR-300`) | whole |  |  | edit remove the deprecated function above, or give its message a removal date |
| `registries` | every declared queue, config key, env var and test subject is used, and every used one declared | whole |  |  | edit the declaration or use above: delete the dead one or declare the missing one; `mix gatehouse.registries --write` drops stale baseline rows |
| `rule_tests` | tests enforcing a declaration rule from outside are reported (`testing/FR-085`) | whole |  |  | edit the rule above: move it into its DSL's verifier, or its row in ops/baselines/rule_tests.tsv |
| `ash_codegen` | touched projects' snapshots and migrations match their resources (`platform/FR-047`) | whole | `compile` |  | edit the resource above, or run `mix ash.codegen <name>` with the project's domains and paths |
| `openspec.check` | every OpenSpec and docs process check | whole | `compile` |  | edit what the Fix: line under each failing check above names |
| `sobelow` | security findings at medium confidence or above | whole |  | security | edit the finding above; a reviewed false positive gets its fingerprint in its package's .sobelow-skips |
| `deps.audit` | no retired package or advisory in mix.lock outside deps.accepted | whole |  | security | edit bump the package above in range (`mix deps.update <package>`), or accept its advisory in deps.accepted with a reason |
| `affected` | unpassed tests, graders and due tiers (`testing/FR-003`) | whole | all above | isolation | edit the failing test in the lane log above |
| `package_repeat` | a changed package's suite gives the same outcome under 3 seeds (`testing/FR-009`) | whole | all above |  | edit the test above: rerun it with the seed shown and remove the order it depends on |
| `test.quarantine` | the quarantined tests (report) | whole | all above |  | edit the failing test in the lane log above |
| `canary` | the products build at this Lagrange commit (report; `LAGRANGE_CANARY=0` skips) (`testing/FR-295`) | whole | `compile` |  | edit the product printed above: file its fix with the Lagrange commit it names |

`mix openspec.check`:

| Check | Fix |
|---|---|
| change shape | edit each directory printed above: give it a .openspec.yaml or move it out of openspec/changes/ |
| openspec validate | edit the change file and line `openspec validate --all` printed above |
| openspec.ids.check | edit the colliding id printed above in the open change; `mix openspec.id.next` gives a free one |
| openspec.status.check | edit each change printed above: its status in tasks.md must match its ticked tasks |
| contract test location | edit each contract test printed above: move it to the path it names |
| pending graders | edit each grader printed above: name an unticked task of its change in `pending:`, or drop the tag |
| scenario links | edit each finding printed above: key a test by the scenario id, or fix the key's module or function; an unlinked scenario may take a row in ops/baselines/unlinked_scenarios.baseline |
| spec bytes | edit each spec printed above only if you want it shorter; `mix gatehouse.openspec.bytes --write` lowers rows |
| archive index | run `mix gatehouse.openspec.archive_index --write` |
| archive binaries | edit each file printed above: record it in its change's evidence/README.md with the revision that holds it, then delete it |
| obligation lock | edit each requirement printed above: restore its obligation, or run `mix gatehouse.openspec.lock --write` in the same commit when the change means it |
| spec refs | edit each ref printed above: point it at the module or file that exists now, or drop it; a name absent on purpose takes a row in ops/baselines/spec_refs.baseline |
| cited ids | edit each citation above: cite an id a spec holds, or bring the requirement into a spec; `mix gatehouse.openspec.cited --write` rewrites the rows |
| cited ids lowered | run `mix gatehouse.openspec.cited --write` |
| archived scenarios promoted | edit each finding above: `mix fix` for a rename, else restore the scenario |
| gates.check | run `mix gates.check --write` |
| docs.rules | edit each rule printed above: end it with `(check: <gate step or tracked path>)` or `(unenforced)` |
| bookkeeping.attributes | edit `.gitattributes`: give each file printed above the `merge=bookkeeping` attribute |

`mix gatehouse.run live`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `test.live` | the tests that call the real agent CLI | whole |  |  | edit the failing test in the lane log above |
<!-- gates:end -->

### Commit

- **`precommit` checks the product, on every commit.** Each step is cheap on
  a warm `_build` and guards a defect in the diff.
- **One run reports every failure, each with its fix**
  (`verification/FR-044`): a failed step does not stop the run, a step whose
  prerequisite failed is skipped by name, and the run ends with a table of
  steps, results, seconds and fixes. A message names the file and line to
  edit (`verification/FR-045`).
- **`mix fix` runs the mechanical fixes**: `precommit`'s steps, then each
  failed step's `run` fix, printing the ones that need a person; raising a
  ceiling never is one. `--dry-run` prints the commands.
  (unenforced)
- **Steps marked `diff` are scoped to the diff** (a step's `paths:` globs,
  or `Ops.DiffScope` for a step that reads content or narrows its argv;
  `Gatehouse.ChangedFiles`), whole when it cannot be read. `prepush` runs
  every step whole and skips a step that passed on the same tree or one its
  scope ignores the differences of (`verification/FR-069`,
  `_build/prepush.passed`).
- **Only a Claude Code session's commit runs `precommit`**, via the `elixir`
  plugin's hook; `.githooks/` has `commit-msg` and `pre-push`.
- **`test` is not in `precommit`**: it made each commit wait minutes.
- **Every step is a check, never a mutation**: `mix format` or `mix
  deps.unlock --unused` as a step could not fail. (unenforced)
- **No step runs twice on one path** (commit, push, trunk push, loop);
  `openspec_check_wiring_test.exs` fails on a repeat.

### Ratchets

- **A ceiling only reports** (`testing/FR-059`): every ceiling or baseline
  overflow prints a `reported:` finding and the step exits 0; a reviewer
  decides. Rules (a source read, a framework subject, a forbidden domain
  edge) still block. `mix design.lint --write` lowers and prunes
  `studio-surface.ceiling` rows.
- **Ceilings and baselines merge by row key** (`verification/FR-050`,
  `FR-051`): `.gitattributes` gives `*.ceiling` and `ops/baselines/*.tsv` the
  `bookkeeping` driver `mix setup` registers. A ceiling row both sides
  changed adds if a count (ours + theirs - base), else takes each field's
  lower; a baseline row conflicts, its marker naming the re-measure command.

### Push

- **`mix openspec.check` checks the process once per push**: `pre-push`
  runs it for another branch, `prepush` for `main`, and `verify` too.
- **Sobelow runs in `prepush`**; its row above names where a reviewed false
  positive goes.
- **`prepush` runs affected tests** (`testing/FR-003`): `mix test.affected`
  runs the files whose closure key has no recorded pass, beside other steps
  (`testing/FR-072`) on one key snapshot (`testing/FR-073`). `mix test.lanes
  --full` is the whole tree (`testing/FR-004`), run after a change to
  `ops/engine_ports.exs` or `Gatehouse.Tests.Closure`. Seed repeats then take the
  files the push changed; `load-sensitive:` marks one that passed alone under
  its seed and fails nothing (`testing/FR-079`).
- **`prepush` runs the open changes' contract graders and the CI-only tiers
  in one pool** (`mix test.affected --gate`): `mix test.contracts [<change>]`
  a lane per app a `contract.yaml` names; `mix test.tiers` a lane for
  `:integration_reference`, `:integration_caddy` via
  `docker/run-routing-tests.sh`, `:linux_bind_mount` on Linux, naming skips.
- **No gate calls a model**; only `mix test.live` runs `:integration_cli`.
- **`pre-push` unsets git's hook environment** (`GIT_DIR`,
  `GIT_INDEX_FILE`), which would aim the suites' scratch repositories here.
- **A push to `main` needs ssh keepalives**, or it dies silently with exit
  141 during `prepush`: `GIT_SSH_COMMAND="ssh -o ServerAliveInterval=20 -o
  ServerAliveCountMax=200"`, then `git rev-list --count origin/main..HEAD`
  is 0.

### Host build

On the host, `lagrange-as` runs a command as
another account (the build account for a checkout and its release), and a
path the build account does not own fails the rehearsal naming it.

The rehearsal is `molecule test -s push_deploy`, run by hand and not in
`precommit` (`deployment/FR-078`). Its data is the sanitized export that
`axonn-rehearsal-export`, in the `backups` role once
`axonn_rehearsal_recipient` is set, leaves as
`/var/lib/axonn/rehearsal/latest.dump.age` by running
the release's `rehearsal_export/1` on a scratch restore
(`deployment/FR-085`; the role names `Axonn.Release`, the Axonn product's).

### Lanes

- **The suites run side by side**, one lane per package with a
  `test/test_helper.exs` and one for `ops` (`Ops.Lanes.base_lanes/0`), each
  its own `mix test`, Postgres container and `TMPDIR`, ports hashed from
  `MIX_TEST_PARTITION`. `LAGRANGE_TEST_LANES` and `LAGRANGE_TEST_CASES` set
  the lanes and their shared cases at once (default 0.5 and 1.5 per
  scheduler); `LAGRANGE_TEST_PARTITIONS` the partitions of a split lane
  (default 4). `mix test.lanes` runs every suite so; up to ten failed tests
  rerun alone, flaky if they pass.
- **A product's lane table may split an app into partitions** and give
  `:machine_global` lanes of its own; every Lagrange lane is `:single`. A
  selected test file under no lane fails the step.
- **Each package runs its own `test` alias in its own directory**, one
  shell-out and log per lane.
- **The build lock is keyed on the path string**: worktrees that symlink one
  `_build` collide, so clone it with `cp -Rc`.

### Loop

- **`verify` is the agent loop's gate 30**: `format --check-formatted`,
  `deps.unlock --check-unused`, `openspec.ash.sync --check`,
  `openspec.check`. Gate 10 compiles; gate 50 (`verify.change`) runs the
  scoped suites.
