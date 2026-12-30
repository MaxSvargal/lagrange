# Gates

The steps are the aliases in `mix.exs`; this page is why they sit where they do.

## Optional built-in steps

| Step | With `Gatehouse.Planner.Diff` | Whole run |
| --- | --- | --- |
| `:credo` | After compile, lint existing changed .ex and .exs files outside deps and _build. Skip an empty set. | Run `mix credo --strict` on a config, baseline or lock change, a read error or a whole plan. |

Choose the step explicitly in the consumer. Keep a whole check before shipping
to catch interactions between files.

## Adding a gate

Use the [Gatehouse usage rules](../../packages/gatehouse/usage-rules.md)
when deciding whether a check should block. Put the evidence in the
existing design or review. No extra form or gate is required.

First try a type, a database constraint or a declaration that prevents
the defect. If a check already catches it, point to that check. Keep an
independent oracle when the declaration itself can be wrong, for example
an incorrect permission or rounding rule. A word in a prompt tells us
nothing about the resulting behaviour. Review prose and sample outcomes
instead of matching phrasing.

Prefer a scoped step with a reproducible counterexample, a valid neighbour
and a concrete fix. Fall back to broader coverage when inputs are unknown.
Report independent causes together. For uncertain rules start with advice
and inspect real false positives, developer wait and repair turns before
making them mandatory. Retire a duplicate only after the retained check
catches the same fault.

### Evidence for a budget

State what is counted and where it is loaded. Link the measurement,
workload and version in the existing design. Compare accepted output,
false refusals, missed defects, wait and total cost including repairs.
Try values on both sides of the boundary. A size snapshot warrants a
warning. A new blocking limit needs measured harm or a documented
capacity limit. Revisit when the model, workload or delivery changes.

The workspace reports document sizes as advice. A product can still
mark a document as hot. Its overrun fails only the diff that touches it.
Skill description size and comment length give advice. An unreachable
skill, a malformed setting or an invalid router still requires a fix.
The context pack cuts optional text to fit its byte allowance.
(check: packages/gatehouse/test/gatehouse/skill_budget_test.exs)

## Tiers

| Tier | Runs | What |
|---|---|---|
| T0 | every commit | `precommit`, run by the `pre-commit` hook for an actor on the staged tree; `mix precommit` is its dry run |
| T1 | every iteration | tests scoped to touched domains, properties at low `max_runs` |
| — | on demand | `mix mutate`, fault injection on the logic authored; never in a gate (`testing.md`) |
| T2 | per change | tenancy + policy matrices, `mix ash.codegen --check`, contract snapshots, browser journeys for the flows it touches |
| T3 | per change | `mix gatehouse.openspec.ash_verify --strict`; LLM evaluator on prose residue only |
| T4 | pre-merge | the train's one prepush (`mix lagrange.land`, the loop's train or main verdict): trial merge with the base in a throwaway worktree, re-run T2 (`mix check`) there; with `handback: [host:]` the fast checks run there and the heavy tiers on the loop host. Lanes and agents never run it |
| — | nightly | full properties, fuzzing, chaos, soak |
| — | weekly | fault-injection audit, escape rate, judge calibration |

Compiler warnings fail. An unexpected migration is a spec
violation.

**Lanes and agents never run a prepush or the full suite** (`gates/FR-1580`,
`deployment/FR-2023`): `mix check`, `mix gatehouse.lanes`, `mix test.lanes`,
`mix gatehouse.handback` and `lagrange-lane-gate REPO prepush` exit 77 for
`GATEHOUSE_ACTOR=agent` without a grant. A lane runs the tests of the files it
touched and `mix precommit` once, and hands back with `prepush=skipped`. The
one prepush is started by the loop's train or main verdict, whose runner sets
`GATEHOUSE_PREPUSH_BY` (`coding-loop/FR-2018`), or by the orchestrator: a
person, `mix lagrange.land` or `lagrange-trainq` (`--grant=orchestrator`).
(check: packages/gatehouse/test/gatehouse/prepush_grant_test.exs)

## Which gate runs what

`Ops.Gates` (`ops/lib/gates.ex`) names each step's prerequisites, scope and
fix. `mix gatehouse.brief --gates` prints the table of every step, generated
from them; `mix gates.check` fails on a step with no fix.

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
- **A proposed contract is checked on the commit that changes it**
  (`verification/FR-1046`): the `proposed_contract` step, which the
  `Gatehouse.OpenSpec` extension adds while `openspec: [proposed_contract:]`
  names a path, runs the proposed contract check on each open change whose
  proposed contract, `specs/` or `tasks.md` the diff changes. Its fix: edit
  each entry it prints. The whole tree is still checked at push, by
  `openspec.check`.
  (check: ops/test/proposed_contract_step_test.exs)
- **The commit is the gate** (`testing/FR-1344`): with `GATEHOUSE_ACTOR`
  `agent`, `runner` or `orchestrator`, the git `pre-commit` hook runs
  `mix gatehouse.run precommit --tree <staged tree>` in the commit's own
  worktree, in place when the working tree is the staged tree and else in
  a shadow worktree at it, records the verdict and refuses a red or
  `environment` end. A verdict that already stands on the tree decides
  at once. A person's commit runs no step. `mix precommit` is an optional
  dry run whose pass the commit reuses.
  (check: packages/gatehouse/test/gatehouse/githooks_commit_gate_record_test.exs)
- **A lane commits once, at its end** (`coding-loop/FR-521`):
  `mix gatehouse.openspec.task_commit CHANGE --ticked` commits every task
  the staged `tasks.md` ticks, each with its `Fault-injection:` and
  `Caught-by:` lines. Per-task history is read from `tasks.md`, never from
  the commit count. A mid-lane commit is a checkpoint before a risky step
  or a handover only.
  (check: packages/gatehouse_openspec/test/task_commit_test.exs)
- **Every step is keyed on the blobs it reads** (`testing/FR-1343`), plus
  its build, its inputs, and its scope and base when it judges a diff, and
  the actor with `actor: true`; a key that holds a pass reports the step
  `cached`. Prepush and the hand-back look up the same keys
  (`testing/FR-1345`). A changed input always runs the step, and an
  unreadable store runs every step.
  (check: packages/gatehouse/test/gatehouse/step_key_test.exs)
- `packages/gatehouse/priv/githooks/` has `commit-msg`, `pre-commit` and `pre-push`.
- **A commit hook's steps end with their commit and wait on a held build
  lock a bounded time** (`testing/FR-2141`, `testing/FR-2142`): a step
  runs in its own process group, ended when git is gone or the hook is
  signalled; each `GATEHOUSE_LOCK_WAIT_S` seconds (default 300) on Mix's
  lock line prints a status line naming the holder, and after six the
  commit is refused with exit 75 and the holder named, with `kill <P>`
  only for a holder whose parent is gone (`gates/FR-1997`).
  (check: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs)
- **The `pre-commit` hook formats the staged files in the formatter
  inputs** (`verification/FR-1101`, `verification/FR-1290`; Gatehouse's
  usage rules): a staged file outside `.formatter.exs` `inputs` is
  committed as staged.
- **A `precommit` of a tree that already passed runs nothing**
  (`testing/FR-1113`): the verdict record holds a green `precommit` for the
  working-tree hash, so `mix precommit` prints `precommit: passed on tree
  <short>, nothing to rerun` and exits 0. `--all` or `--base` always runs.
  (check: packages/gatehouse/lib/gatehouse/gates.ex)
- **`test` is not in `precommit`**: it made commits wait.
- **Every step is a check, never a mutation**: `mix format` or `mix
  deps.unlock --unused` as a step never fails. (unenforced)
- **No step runs twice on one path** (commit, push, trunk push, loop);
  `openspec_check_wiring_test.exs` fails on a repeat.

### Ratchets

- **A limit only reports** (`testing/FR-059`), to the diff that touched
  it; `mix gatehouse.limits` lists every row. Rules (a source read, a
  framework subject, a forbidden domain edge) still block.
- **Ceilings and baselines merge by row key** (`verification/FR-050`,
  `FR-051`): the `bookkeeping` driver in Gatehouse's usage rules.
- **A product's ceiling rises only by a person's raise commit**
  (`verification/FR-1277`): a person `persons:` of `.gatehouse.exs` lists
  runs `mix gatehouse.ceiling.raise NAME VALUE --reason TEXT`, which commits
  only the ceiling file with `Approved-By: person`, `Person:` and
  `Ceiling-Raise:`. The product preset's `ceilings` step and `readonly` read
  the base..HEAD range, not the branch, so the detached prepush of `main`
  accepts that raise and nothing wider; an agent or runner actor is refused.
  It replaces about 25 of the 82 lines of RESHER's `tools/gates/readonly.ex`
  (`approved_only?/3`, counted 2026-11-14).
  (check: packages/gatehouse/test/gatehouse/ceiling_raise_test.exs)
- **A task text changes only by an SCR or a person's commit**
  (`verification/FR-1004`, `FR-1423`): `task_ledger` accepts a rewritten
  task when the last one-parent commit on that `tasks.md` since the base
  carries the full person trailer set of `verification/FR-1302`
  (`Approved-By: person`, `Approval-Rule: by-name`, a non-empty `Person:`)
  and `Change:` naming the change, and the working tree holds its text; the
  pass line names that commit. A lost task stays a finding.
  (check: packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_person_test.exs)

- **A contract test written after approval goes through `--reapprove`**
  (`verification/FR-1117`): an agent writes it to the change's
  `proposed/contract/`, never to `contract/`, and the hand-back names
  `mix gatehouse.openspec.approve CHANGE --by orchestrator --reapprove
  --commit`, which moves it when the contract names it and keeps the status.
  (check: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs)

### Debt

- **A debt marker the work adds carries its annotation**
  (`testing/FR-1440`): a `TODO`, `FIXME`, `XXX` or `HACK` comment, a
  `:skip` tag, a `# sobelow_skip`, `# credo:disable-for-` or
  `@dialyzer {:nowarn` line added to an `.ex` or `.exs` file needs
  `debt: CLOSING YYYY-MM-DD` in a comment on its line or the line above,
  CLOSING an open change or a `@handle`, the date after today. The
  `debt_markers` rule of `source_rules` refuses one without; a line that was
  there before the work is not judged.
  (check: packages/gatehouse/test/gatehouse/debt_markers_test.exs)
- **The debt ledger is computed, never stored** (`testing/FR-1439`):
  `mix gatehouse.debt` reads quarantine tags, markers, `debt: true` ratchet
  rows, blocked and measurement tasks of approved changes, open parks, test
  files over `slow_ms`, pins and the manual TSV at each run, prints the
  entries by origin with their cost per metric, the budget, the expired
  entries and the trend, and appends one `debt_total` event a day.
  (check: packages/gatehouse_openspec/test/gatehouse/open_spec/debt_test.exs)
- **Due debt becomes one draft** (`testing/FR-1441`): `mix gatehouse.debt
  due --write` writes `pay-the-debt-due-<date>` at `priority: 0`, a task per
  expired entry and, over the budget, per costliest entry until the rest
  fits. Both commands exit 0. Keys under `openspec: [debt:]`: `budget`
  (none by default), `slow_ms` (10000), `default_days` (30, how long an
  entry with no end date runs from its first `debt_total`), `ledger` (the
  manual TSV: what, where, metric, cost, expiry, closing) and `pins`
  (`[{dep, checkout}]`).
  (check: packages/gatehouse_openspec/test/mix/tasks/gatehouse_debt_test.exs)

### Push

- **`mix openspec.check --all` runs once per push**: `pre-push` on every
  branch, `main` included, and `verify`. Without `--all` it
  returns at once on a tree, check build, fork and actor it passed (`testing/FR-1172`).
  `mix check` runs it without `--all`: a check that declares `paths:` and
  passed on its content key is reported as passed earlier, and a check that
  reads the whole tree runs; `mix check --all` passes `--all` through
  (`testing/FR-1290`).
- **A push to `main` needs only the landing's green `precommit` on its
  head** (`testing/FR-1190`, `testing/FR-9158`): the hook runs `mix
  gatehouse.passed precommit <sha>`, which reads the precommit verdict of the
  commit's tree (`testing/FR-1113`), and a recorded `prepush` pass counts too.
  No push waits on a `prepush` pass, but a range that deletes or renames a
  package reads it, since only its canary step proves no product still names
  the package (`testing/FR-1043`). The whole `mix check` otherwise proves
  `main` after the move
  (`deployment/FR-295`, `prove-main-on-each-move`), and its red files a
  repair item (`coding-loop/FR-238`, `repair-a-red-main-by-itself`). Owner
  rule of 2026-12-10.
  (check: packages/gatehouse/test/gatehouse/passed_precommit_test.exs)
- **A product's `precommit` and `prepush` aliases end with
  `gatehouse.passed.record GATE`** (`testing/FR-1286`), or a green run
  leaves no pass and the trunk `pre-push` hook refuses the push. A
  `precommit` record is a verdict on the working tree, kept on a dirty tree
  (`testing/FR-1191`). The product preset's `alias_check` step in
  `precommit` (`mix gatehouse.alias.check`) fails on such an alias before
  any push, and the hook's refusal names the missing step. RESHER's
  `prepush` alias lacked it on 2026-11-14: 1 blocked landing.
  (check: packages/gatehouse/test/gatehouse/alias_check_test.exs)
- **A served product answers health and runs one-off commands through the
  release kit** (`deployment/FR-390` to `FR-392`):
  `LagrangeApp.Release.start_offline/2`, `pending_migrations/1` and
  `LagrangeApp.Health.Plug`, which the probe of `deployment/FR-387` reads
  ([`lagrange_app`'s usage rules](../../packages/lagrange_app/usage-rules.md)).
  It replaces about 161 product lines in RESHER (77 of `lib/resher/release.ex`,
  60 of `lib/resher/platform/health.ex`, 24 of
  `lib/resher_web/controllers/health_controller.ex`, counted 2026-11-14).
  (check: packages/lagrange_app/test/lagrange_app/health_test.exs)
- **`boundary.packages` and `gettext` report each package** to the build
  registry (`testing/FR-1124`, `testing/FR-1426`): a suite lane waits for the
  packages its directory reads, not for either whole step.
  (check: ops/test/gates/gettext_per_package_test.exs)
- **`prepush` runs affected tests** (`testing/FR-003`, `FR-072`, `FR-073`) on
  one key snapshot ([`testing-runs.md`](testing-runs.md)), then seed repeats of
  the push's changed files (`testing/FR-079`).
- **A test's key covers its closure** (`testing/FR-003`): under the
  default `GATEHOUSE_CLOSURE=node`, the hash of every function, body,
  attribute and docs node it reaches, plus its leaf files, the globals,
  its app's `mix.exs` and helper (`testing/FR-1297`); under
  `GATEHOUSE_CLOSURE=module` or `tests: [closure: :module]`, the way back, the bytes of every file it
  reaches. The mode is in the
  key, so a pass under one mode is never read under the other
  (`testing/FR-1298`). (check: packages/gatehouse/test/gatehouse/tests/closure_mode_test.exs)
- **`prepush` pools the open changes' contract graders and the CI-only
  tiers** (`mix test.affected --gate`): `mix test.contracts [<change>]`, a
  lane per app a `contract.yaml` names; `mix test.tiers`, a lane each for
  `:integration_reference`, `:integration_caddy` and `:linux_bind_mount` on
  Linux, naming skips.
- **`pre-push` unsets `GIT_DIR` and `GIT_INDEX_FILE`**, which would aim the
  suites' scratch repositories here.
- **Land with `mix lagrange.land BRANCH... --batch NAME --push`** (`coding-loop/FR-357` to `FR-359`; `--plan` forecasts only, no `--batch` keeps the `land/NAME` path of `coding-loop/FR-249`). (check: ops/test/land_batch_test.exs)
- **Land a host-proven train with `mix lagrange.land --prepush SHORT --push`** (or `--train BRANCH`; `coding-loop/FR-649`): it waits on the loop host's run, refuses a red run or a `main` that moved past it, imports the pass in a throwaway worktree into this checkout's ledger, and pushes one leased atomic push per remote of `land: [publish:]`; a rerun pushes only the refs that lag and else prints `already landed`. Without `--push` it prints the pushes. (check: ops/test/land_host_test.exs)
- **A train takes at most `land: [max_lanes:]` queued lanes and splits when red** (`coding-loop/FR-849`, `FR-850`; SCR-001 and SCR-002 of `keep-one-train-in-flight`, proposed): `Gatehouse.OpenSpec.Land.Train` forms it once the newest entry settled `settle_s` or the oldest waited `max_wait_s`, approvals first, merged in queue order. A tree red splits in halves, proved smallest first before any queued lane; a culprit red alone is held with its log, a head red alone twice joins no train, and a host or base red reruns once. The flight record, the express train and the `status` lines are not built yet. (check: packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_split_test.exs)
- **`mix gatehouse.push` pushes `main`** (`verification/FR-1166`): when
  main moved meanwhile, it rebases, the `pre-push` hook gates the rebased
  tree, and it pushes again, at most three times; a conflict aborts the
  rebase and names the files.
- **A push to `main` needs ssh keepalives**, or it dies silently with exit
  141 during `prepush`: `GIT_SSH_COMMAND="ssh -o ServerAliveInterval=20 -o
  ServerAliveCountMax=200"`.
- **The `push_deploy` rehearsal runs by hand** (`deployment/FR-078`):
  [`lagrange_host`'s usage rules](../../packages/lagrange_host/usage-rules.md).
- **The products' canary builds run after a landing, not in `prepush`**
  (`testing/FR-295`, `deployment/FR-418`, `deployment/FR-419`): `prepush`
  builds only a product marked `blocking: true` in `ops/canary.exs` (`example`)
  and runs the removal check (`testing/FR-1043`). A push that moves `main` of a
  mirror row marked `canary: true` makes the mirror's `post-receive` hook write
  the sha to `lagrange-canary-request`; the prepush account's
  `lagrange-canary.path` starts `lagrange-canary`, which runs `mix
  lagrange.canary --landed <sha> --host` inside the heavy-run hold and appends
  one `canary` row to the verdict stream: `ok`, or `warned` with
  `failed=PRODUCT:STEP,...` (never `red`). The host never builds Axonn: the
  list is a constant of `Ops.Canary`, applied before any fetch. A landing
  during a run costs one more run at the newest sha
  (check: packages/lagrange_host/test/loop_host_canary_test.exs)
- **`main` is proved whole each night** (`deployment/FR-258`,
  `deployment/FR-295`): a landing pushes `main` and `green` together, and
  no push starts a proof. The loop host's nightly `lagrange-green-full.timer`
  runs, for each repository marked prepush in turn, `lagrange-prepush <repo>
  main <tip> --nightly`, which is `mix check` and then `mix test.tiers`. A pass moves `refs/heads/green` to the tip, forward
  only; a failure writes the log path to `lagrange-green-failed` in the
  mirror, which `mix lagrange.loop status` shows as `Red main:`
  (`coding-loop/FR-238`), and holds no landing. Each run records its verdict
  in `lagrange-green-full`, and a tip it names is not proved again: to prove
  it again, delete that file and `lagrange-green-failed`, then start
  `lagrange-green-full.service`.
  The server loops' Lagrange checkouts follow `green`: the repository row's
  `branch` is `green`. `mix gatehouse.passed.import prepush <commit> --from
  <ssh-target>:<checkout-path>` still records a loop host's pass locally
  (`testing/FR-1111`)
  (check: packages/gatehouse/test/gatehouse/pass_import_test.exs).

### Environment

- **A step the machine failed ends `environment`, not `failed`**: a full
  disk, a read-only file system or Docker down, shown by a signature in the
  step's message and confirmed by a probe. The run exits 75, keeps no
  verdict, catch or memory row for it, and a `prepush` below its disk floor
  starts no step (`GATEHOUSE_DISK_FLOOR`, MB). `mix gatehouse.disk` asks the
  floor's question; `mix gatehouse.lanes.prune` frees space.
  (check: packages/gatehouse/test/gatehouse/environment_test.exs)
- **Every `GATEHOUSE_*` knob is one table**, `Gatehouse.Config.knobs/0`;
  `mix gatehouse.config` prints each with the value in force and its source.
- **`mix gatehouse.heavy room --running N` asks whether new work may
  start** (`testing/FR-1433`): exit 75 while N pieces of work run and the
  five-minute load is at the seat's ceiling, 0 otherwise; it takes
  nothing. The orchestrator asks it before each local spawn
  (`coding-loop/FR-619`).
  (check: packages/gatehouse/test/mix/tasks/gatehouse_heavy_room_test.exs)
- **An overload red of `affected` reruns only what load can change**
  (`testing/FR-1422`): a red with a test that failed alone is not rerun,
  and any other reruns once with `mix gatehouse.step affected --files` over
  the files its first run did not pass, `--all` when it named none.
  (check: packages/gatehouse/test/gatehouse/gates_overload_scope_test.exs)

### Lanes

- **The suites run side by side** (`Ops.Lanes`), each lane its
  own `test` alias, directory, log, Postgres container and `TMPDIR`, ports
  hashed from `MIX_TEST_PARTITION`.
- **Every Lagrange lane is `:single`**; a product's table may split one
  (Gatehouse's usage rules).
- **`mix openspec.id.next` reserves the ids it prints** for the branch
  (`verification/FR-1105`).
  (check: packages/gatehouse_openspec/test/gatehouse/open_spec/id_reservation_test.exs)
- **`mix openspec.id.next` also claims each id on the shared remote** as
  `refs/ids/<id>` (`id_remote:`, `server` by default), so clones see each
  other; `--claim ID` claims one written by hand (`verification/FR-1158`).
  (check: packages/gatehouse_openspec/test/gatehouse/open_spec/id_remote_test.exs)
- **`unreserved ids`**: a requirement id the branch adds and nobody reserved
  fails an agent with the `--claim` command; it is advisory for a person or
  a clone with no remote (`verification/FR-1160`).
  (check: packages/gatehouse_openspec/test/gatehouse/open_spec/unreserved_ids_test.exs)
- **A claim is read, never fetched into a local ref** (`coding-loop/FR-939`):
  `git ls-remote REMOTE refs/claims/C`, then `git cat-file -p SHA`, with
  `git fetch REMOTE SHA` when the blob is not local. A refspec from
  `refs/claims/` or `refs/ids/` to a local ref stores a blob that breaks
  every gc of the clone; the `claim_fetch` rule names it in code, skills
  and these docs. (check: source_rules)

### Loop

- **`verify` is the agent loop's gate 30**: `format --check-formatted`,
  `deps.unlock --check-unused`, `openspec.ash.sync --check`,
  `openspec.check`. Gate 10 compiles; gate 50 (`verify.change`) runs the
  scoped suites.
- **No lock keeps a change from starting** (`coding-loop/FR-403`): changes
  whose paths, resources or requirements overlap start together and merge
  at the serial landing; a real conflict returns to the later run.
  `loop: [shared_paths:, exclusive_paths:]` are read by nothing.
