# Gates

The steps are the aliases in `mix.exs`; this page is why they sit where they do.

## Tiers

| Tier | Runs | What |
|---|---|---|
| T0 | every iteration | `mix precommit` |
| T1 | every iteration | tests scoped to touched domains, properties at low `max_runs` |
| — | on demand | `mix mutate`, fault injection on the logic authored; never in a gate (`testing.md`) |
| T2 | per change | tenancy + policy matrices, `mix ash.codegen --check`, contract snapshots, browser journeys for the flows it touches |
| T3 | per change | `mix gatehouse.openspec.ash_verify --strict`; LLM evaluator on prose residue only |
| T4 | pre-merge | `mix gatehouse.handback`: trial merge with the base in a throwaway worktree, re-run T2 (`mix prepush`) there |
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
| `text` | no Cyrillic outside the allowlist (`verification/FR-1040`) | whole |  |  | edit each file:line above in English, or its words in translation data; only a person adds a `text: [allow:]` entry |
| `readonly` | an agent's diff leaves the `readonly:` paths alone (`verification/FR-1003`) | whole |  | security | edit nothing under the path above: undo the change, and ask a person to make it if it is needed |
| `prompt_names` | every mix task and path a shipped prompt names exists (report) (`platform/FR-213`) | whole |  |  | edit each file:line above: name a task or path that exists; only a person adds a `prompt_names: [allow:]` entry |
| `doc_links` | every relative link and anchor in the agent docs resolves (`verification/FR-1081`) | diff |  |  | edit each file:line above: retarget the link, or drop the sentence |
| `task_ledger` | an agent's diff keeps each change's tasks and ticks a task with its evidence (`verification/FR-1004`) | whole |  | security | edit the tasks.md above: put the task or its text back, or add the line its tick needs; a person commits a deliberate rewrite |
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
| `signal_listeners` | no inline signal listener runs in the commit of an emitter in another domain (`platform/FR-122`) | diff | `compile` |  | edit each listener above: deliver it with AshOban.Signals, or make the operation a Reactor |
| `pubsub_check` | no module outside a live view subscribes to a resource's PubSub topic (`platform/FR-120`) | diff | `compile` |  | edit each module above: fold the topic in a live view, or listen to a signal with AshOban.Signals |
| `described_actions` | every public action of a package resource has a `description` | diff | `compile` |  | edit each action above: give it a `description` |
| `gettext` | a package's committed gettext catalogue is what a fresh extract and merge writes | diff |  |  | edit each package printed above: run `MIX_ENV=test mix gettext.extract --merge` in it and commit its priv/gettext |
| `migrations.check` | a new package migration the serving release would not survive fails (`deployment/FR-072`, `deployment/FR-235`) | diff |  |  | edit each migration above: ship it as expand then contract, or mark it `@contraction true` with its `@moves` |
| `check_comments` | a comment in a base template speaks to the application's editor (`platform/FR-217`) | diff |  |  | edit each file:line above: rewrite the comment as a rule for the application |
| `ash_codegen` | touched projects' snapshots and migrations match their resources (`platform/FR-047`) | diff | `compile` |  | edit the resource above, or run `mix ash.codegen <name>` with the project's domains and paths |
| `dead_paths` | Every path and glob a gate's configuration names matches a file | whole |  |  | edit the entry in the gate's configuration |

`mix prepush`:

A step not listed is in an earlier table, run whole.

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `packages compile alone` | kernel packages compile alone, and the starter product installs, boots and runs (`engine/FR-450`, `platform/FR-004`, `platform/FR-065`, `platform/FR-076`) | whole |  |  | edit the package file and line the compiler above |
| `layers` | wrong-way layer refs past the ceiling fail; new compile-time edges reported (`platform/FR-025`, `FR-046`, `FR-064`) | whole | `compile` |  | edit the reference above: name a lower layer's public module |
| `deprecations` | deprecations more than 30 days past their removal date fail (`testing/FR-300`) | whole |  |  | edit remove the deprecated function above, or give its message a removal date |
| `openspec.check` | every OpenSpec and docs process check | whole | `compile` |  | edit what the Fix: line under each failing check above names |
| `sobelow` | security findings at medium confidence or above | whole |  | security | edit the finding above; a reviewed false positive gets a row with a reason in its project's .sobelow-skips.tsv |
| `deps.audit` | no retired package or advisory in a tracked mix.lock outside deps.accepted | whole |  | security | edit run the writer each finding above names for its lock, or accept its advisory in deps.accepted with a reason |
| `affected` | unpassed tests, graders and due tiers (`testing/FR-003`) | whole | all above | isolation | edit the failing test in the lane log above |
| `package_repeat` | a changed package's suite gives the same outcome under 3 seeds (`testing/FR-009`) | whole | all above |  | edit the test above: rerun it with the seed shown and remove the order it depends on |
| `test.quarantine` | the quarantined tests (report) | whole | all above |  | edit the failing test in the lane log above |
| `canary` | the products build at this Lagrange commit (report; `LAGRANGE_CANARY=0` skips) (`testing/FR-295`); a removed package a product names refuses (`testing/FR-1043`) | whole | `compile` |  | edit the product printed above: file its fix with the Lagrange commit it names; on a refusal, drop the removed package from the product first |

`mix openspec.check`:

| Check | Fix |
|---|---|
| change shape | edit each directory printed above: give it a .openspec.yaml or move it out of openspec/changes/ |
| change files | edit each file printed above: move a one-off script to the scratchpad, a grader under contract/, an output under evidence/ |
| consumers | edit each draft printed above: declare its level:, and give a platform draft a ## Consumers section with two consumers, the first naming a path, and Cost: and Escape hatch: lines |
| openspec validate | edit the change file and line `openspec validate --all` printed above |
| openspec.ids.check | edit the colliding id printed above in the open change; `mix openspec.id.next` gives a free one |
| openspec.status.check | edit each change printed above: its status in tasks.md must match its ticked tasks |
| proposed contract | edit each draft printed above: list in proposed/contract.yaml every scenario its tasks name, and only its own spec's scenarios |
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
| ash sync | run `mix gatehouse.openspec.ash_sync` |
| evidence | edit each spec line printed above: point the `Evidence:` line at the archived delta that holds it, or delete it; `mix gatehouse.openspec.evidence` moves a dated paragraph |
| gates.check | run `mix gates.check --write` |
| tier table | run `mix lagrange_test_kit.tier_table --write` |
| docs.rules | edit each rule printed above: end it with `(check: <gate step or tracked path>)` or `(unenforced)` |
| bookkeeping.attributes | edit `.gitattributes`: give each file printed above the `merge=bookkeeping` attribute |
| bookkeeping.debt | edit each row printed above: pay it, or give it `# owner: <handle> until: <date>`; each file: an entry in `bookkeeping: [ratchets:]` |

`mix gatehouse.run live`:

| Step | Checks | Scope | Needs | Guards | Fix |
|---|---|---|---|---|---|
| `test.live` | the tests that call the real agent CLI | whole |  |  | edit the failing test in the lane log above |
<!-- gates:end -->

### Commit

- **`precommit` checks the product on every commit.** Each step is cheap on
  warm `_build`.
- **One run reports every failure, each with its fix** (`verification/FR-044`,
  `FR-045`; Gatehouse's usage rules).
- **`mix fix` runs `precommit`'s steps**, then each failed step's `run` fix,
  printing the ones that need a person; raising a ceiling never is one.
  `--dry-run` prints the commands.
  (unenforced)
- **Steps marked `diff` read only the diff** (`Ops.DiffScope`,
  `verification/FR-069`), whole when it cannot be read; how `prepush`
  skips a passed step: Gatehouse's usage rules.
- **Only a Claude Code session's commit runs `precommit`**, via the `elixir`
  plugin's hook; `.githooks/` has `commit-msg` and `pre-push`.
- **`test` is not in `precommit`**: it made commits wait.
- **Every step is a check, never a mutation**: `mix format` or `mix
  deps.unlock --unused` as a step never fails. (unenforced)
- **No step runs twice on one path** (commit, push, trunk push, loop);
  `openspec_check_wiring_test.exs` fails on a repeat.

### Ratchets

- **A ceiling only reports** (`testing/FR-059`): an overflow prints a
  `reported:` finding and the step exits 0. Rules (a
  source read, a framework subject, a forbidden domain edge) still block.
- **Ceilings and baselines merge by row key** (`verification/FR-050`,
  `FR-051`): the `bookkeeping` driver in Gatehouse's usage rules.

### Push

- **`mix openspec.check` runs once per push**: `pre-push` on a branch
  other than `main` or `master`, `prepush` on `main`, and `verify`.
- **`prepush` runs affected tests** (`testing/FR-003`, `FR-072`, `FR-073`) on
  one key snapshot ([`testing-runs.md`](testing-runs.md)), then seed repeats of
  the push's changed files (`testing/FR-079`).
- **`prepush` pools the open changes' contract graders and the CI-only
  tiers** (`mix test.affected --gate`): `mix test.contracts [<change>]`, a
  lane per app a `contract.yaml` names; `mix test.tiers`, a lane each for
  `:integration_reference`, `:integration_caddy` and `:linux_bind_mount` on
  Linux, naming skips.
- **`pre-push` unsets `GIT_DIR` and `GIT_INDEX_FILE`**, which would aim the
  suites' scratch repositories here.
- **A push to `main` needs ssh keepalives**, or it dies silently with exit
  141 during `prepush`: `GIT_SSH_COMMAND="ssh -o ServerAliveInterval=20 -o
  ServerAliveCountMax=200"`.
- **The `push_deploy` rehearsal runs by hand** (`deployment/FR-078`):
  [`lagrange_host`'s usage rules](../../packages/lagrange_host/usage-rules.md).
- **A push to `main` reads a recorded pass** (`testing/FR-940`): `mix
  prepush` that passes on a clean tree appends `prepush<TAB>commit<TAB>tree`
  to `_build/prepush.passed`, and `pre-push` runs `mix gatehouse.passed
  prepush <sha>` for each pushed trunk head, refusing one with no row and
  naming `mix prepush`. Run `mix prepush`, then push; the push runs no suite.

### Lanes

- **The suites run side by side** (`Ops.Lanes`), each lane its
  own `test` alias, directory, log, Postgres container and `TMPDIR`, ports
  hashed from `MIX_TEST_PARTITION`; a red lane's failed tests rerun alone.
- **Every Lagrange lane is `:single`**; a product's table may split one
  (Gatehouse's usage rules).
- **`mix openspec.id.next` reserves the ids it prints** for the branch
  (`verification/FR-1105`).
  (check: packages/gatehouse_openspec/test/gatehouse/open_spec/id_reservation_test.exs)

### Loop

- **`verify` is the agent loop's gate 30**: `format --check-formatted`,
  `deps.unlock --check-unused`, `openspec.ash.sync --check`,
  `openspec.check`. Gate 10 compiles; gate 50 (`verify.change`) runs the
  scoped suites.
