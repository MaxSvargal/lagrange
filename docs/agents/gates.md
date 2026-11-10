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
- **Only a Claude Code session's commit runs `precommit`**, via the `elixir`
  plugin's hook; `.githooks/` has `commit-msg` and `pre-push`.
- **The `pre-commit` hook formats what is staged** (`verification/FR-1101`;
  Gatehouse's usage rules).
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

### Push

- **`mix openspec.check --all` runs once per push**: `pre-push` on every
  branch, `main` included, `prepush`, and `verify`. Without `--all` it
  returns at once on a tree, check build, fork and actor it passed (`testing/FR-1172`).
  A push to `main` then runs `mix precommit` (`testing/FR-1112`), which
  returns at once on a tree that already passed (`testing/FR-1113`).
  `pre-push` reads no `prepush` pass.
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
- **`mix lagrange.land BRANCH... [--name NAME]` lands up to the push**
  (`coding-loop/FR-249`): a `land/NAME` worktree from `origin/main` made by
  `mix gatehouse.lane.new`, each branch merged with `git merge --no-edit` as
  the orchestrator, `origin/main` merged in, one `mix prepush`
  (`--since origin/green` when `green` was the merged `main`, whole
  otherwise), and `origin/main` fetched again; if it moved, it is
  merged and proved once more (`coding-loop/FR-251`, two rounds; a conflict
  aborts the merge). After a merge that changed a `mix.lock` it
  runs `mix deps.get` in that lock's directory first (`coding-loop/FR-255`). It
  prints one atomic push of `HEAD` to `main` and `green`, each leased on
  the commit it read, and never pushes; the first red step stops it with its fix, and a second run
  reuses the tree. (check: ops/test/land_test.exs)
- **`mix gatehouse.push` pushes `main`** (`verification/FR-1166`): when
  main moved meanwhile, it rebases, the `pre-push` hook gates the rebased
  tree, and it pushes again, at most three times; a conflict aborts the
  rebase and names the files.
- **A push to `main` needs ssh keepalives**, or it dies silently with exit
  141 during `prepush`: `GIT_SSH_COMMAND="ssh -o ServerAliveInterval=20 -o
  ServerAliveCountMax=200"`.
- **The `push_deploy` rehearsal runs by hand** (`deployment/FR-078`):
  [`lagrange_host`'s usage rules](../../packages/lagrange_host/usage-rules.md).
- **`main` is proved after it lands** (`deployment/FR-258`): the loop
  host's mirror starts `lagrange-prepush main <sha>` after each push of
  `main`; a pass moves `refs/heads/green` to the sha, forward only, and a
  failure writes the log path to `lagrange-green-failed` in the mirror,
  which `mix lagrange.loop status` shows as `Red main:` (`coding-loop/FR-238`).
  A proof runs `mix prepush --since <green>`, which scopes the steps by the
  paths changed since `green` (`verification/FR-1180`); it runs whole when
  there is no `green`, the last whole proof failed, `.gatehouse.exs` or a
  test global changed, or the account's nightly `lagrange-green-full.timer`
  asks (`deployment/FR-295`).
  A `lagrange-green.timer` starts the proof service every 10 minutes too, so a request
  the path unit missed is proved from the tip of `main`; with nothing to prove it
  starts no proof (`deployment/FR-262/S11`).
  To prove a main again after a flaky failure, delete `lagrange-green-failed`
  in the mirror (a marker naming the tip stops every run), then create
  `lagrange-green-full-request` there (only its existence is read; the
  ask is dropped when `lagrange-green-full` already names the tip).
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

### Loop

- **`verify` is the agent loop's gate 30**: `format --check-formatted`,
  `deps.unlock --check-unused`, `openspec.ash.sync --check`,
  `openspec.check`. Gate 10 compiles; gate 50 (`verify.change`) runs the
  scoped suites.
