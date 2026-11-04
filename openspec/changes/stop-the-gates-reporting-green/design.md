## Context

See proposal.md, Why. `Canary.report/1` (`ops/lib/canary.ex:63-69`) prints a yellow fail and returns `:ok`. `Gatehouse.Gates.attempt/2` (`gates.ex:194-198`) treats only `{:error, _}` and a raise as failure. The ledger hash (`gates.ex:450-457`) covers framework source and not the product. That last point comes from reading the code, so task 1.2 proves it first.

`.gitlab-ci.yml:17-23` runs `mix prepush`, but the only remote is GitHub, which has no `.github` directory and 0 workflows. Branch protection answered 403 to the API, so it is unverified, and so is any GitLab mirror. `core.hooksPath` is an absolute path into `~/Documents/Projects/lagrange`.

## Goals / Non-Goals

**Goals:** the ledger can be trusted, and a dead check is visible.

**Non-Goals:** new checks. Each thing here makes an existing check honest.

## Decisions

### D1. Outcome is a value, not a colour

`attempt/2` returns one of `:ok`, `{:warned, detail}`, `{:failed, detail}` or `{:skipped, reason}`. The ledger stores the same four. Rejected: a side file of canary results, since it leaves `ok` in the ledger. A report-only step returning `:ok` with findings is the defect, so report-only steps return `{:warned, detail}` when they have findings. That covers `effects.check` and `test.quarantine` without making them block.

### D2. The canary hash takes the product's commit

Each step may give extra hash inputs, and the canary gives the product's resolved `main` commit. Rejected: never caching the canary, which adds a clone to every rerun. The canary passes `--all` to the product's precommit so that an empty diff scopes nothing out.

### D3. GitHub Actions replaces the stale CI file

The workflow runs `mix prepush` with Postgres as a service. `.gitlab-ci.yml` is deleted after task 3.1 confirms no mirror. If a mirror lives, the workflow still lands and the question goes to the owner. Remote minutes are the cost, and the gain is the only enforcement that does not need a laptop. Rejected: a stronger local hook, which has the same failure.

### D4. Async commits are a source rule

The rule looks for `async: true` in a test that names `Sandbox.mode(_, :auto)`, `unboxed_run` or the commit helpers task 4.1 finds in the two known tests. Rejected: a runtime check, since the victim fails far from the culprit, as the comment at `compaction_pass_log_test.exs:69` shows.

### D5. Enforcement of each rule

| Rule | Mechanism |
|---|---|
| Outcome is honest | `attempt/2`'s return type and `FR-923` tests |
| Dead checks fail | Each pass returns a failure, and config globs are checked at load |
| Remote gate | The workflow itself, checked by `FR-925/S1` |
| No async commits | Source rule in `precommit` |

### D6. A warned step replays on unchanged state, a skipped step reruns

The rerun ledger records `:ok` and `{:warned, detail}`, each under the step's tree and inputs. A warned row reports as `warned earlier` with its finding, so a retry neither clones the products again nor forgets what they said. It does not count as a catch again. A skipped step records nothing, because it never looked. Inputs that cannot be read (`nil`) record nothing and reuse nothing. Warned and skipped count as green when the ledger is removed after a run.

### D7. Why a canary row can be reused

The stamp is `git ls-remote` per product, so resolving costs one round trip and no clone. A product named in `ops/canary.exs` that cannot be fetched is `skipped`, not failed: the push gate cannot fix it, and FR-295 says a product never blocks.

### D8. `test.quarantine` calls the task with `Mix.Task.rerun`

The `quarantine` step runs `gatehouse.quarantine --check` first. `Mix.Task.run` runs a task once per VM, so through the alias the report lane answered `:noop` and never ran. That is the same false green this change exists for, so the step reruns the task.

### D9. Each gate names a live path, for every configuration shape

`Gatehouse.DeadPaths` is a blocking check that `Gatehouse.Gates.steps/2` adds to precommit and prepush, last and with no prerequisite. It is there for a gate module, a keyword list and the defaults alike, so a product cannot be missing it, and a product's dead path shows as a failed step in the canary's warned line. A product with `table:` regenerates it with `mix gates.check --write` on its next pin. `package_surface.products` stays out of the table, because `tmp/canary/*` exists only after a canary run. An extension lists its section's keys through the optional `Gatehouse.Config.Section.paths/0`, so `gatehouse` does not name `openspec`.

The first run found three entries, and nothing else:

| Entry | Fate |
|---|---|
| `ops/baselines/engine_product_words.tsv`, a `source_rules` path | Removed. `engine/FR-428/S1` says the file does not exist, and the `core.ex` rule forbidding it stays. |
| `**/prose.ceiling`, a bookkeeping kind | Removed from Lagrange's configuration. The kind stays in `Gatehouse.Bookkeeping` because Axonn's prose ceilings use it. |
| `**/studio-surface.ceiling`, a bookkeeping kind | Removed the same way, for the same reason. |

Axonn's first canary run raised instead of reporting, because a step's `{a,b/c}` is good to `Gatehouse.Glob` and refused by `:filelib`. The check now walks each alternative, and Axonn's six dead entries show as findings for its next pin.

A new project failed on the kinds the installer writes, whose ratchets it has yet to grow. So `Bookkeeping.default_kinds/0` is out of the check's reach, and a kind a project wrote itself stays in.

### D10. A report-only check may say it could not look

`testing/FR-924` as first written fails any check that could not reach its verdict. That contradicts `testing/FR-295`, where a product that cannot be fetched never blocks, and `testing/FR-297`, where an unreachable advisory feed is reported. So the requirement fails a check that blocks, and holds a report-only check to `warned` or `skipped`. `deps.audit` keeps its reported feed outage, now `warned`.

### D11. A stale beam resolves no spec ref

Axonn's `_build` held the beams of about twenty apps it had deleted, and a step that puts every `_build/*/lib/*/ebin` on the code path made them loadable. `spec refs` then called two baseline rows resolved that no source defines. A loaded module now resolves only when its beam belongs to the project, one of its apps or one of its dependencies.

### D12. The canary syncs skills as an upgrade does

`mix lagrange.upgrade` runs `usage_rules.sync --yes` after the pin moves, and the canary did not, so a clone at the product's old skills failed `usage_rules` where an upgraded checkout passed. The canary now runs the same sync before `precommit --all` when `mix.exs` holds a `usage_rules:` config. Its `assets.stale` and `gettext` reds are not answered here: a fresh clone holds no built bundles, and the gettext difference was not traced.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Gates.attempt/2` | Extended. A second runner is rejected. |
| `Gatehouse.Bookkeeping.stale/3` | Adopted for the dead-path check where a file already uses it. |
| `gatehouse.githooks` | Extended with `--check`, and Axonn's hand-rolled install goes in `keep-one-copy-of-the-tooling`. |
| `testing/FR-295` | Kept. `warned` is how it reports. |
| `.gitlab-ci.yml` | Its commands move to the workflow. |

## Risks / Trade-offs

- [A run that was green turns red everywhere at once] → Task 2 lists every newly failing entry before it blocks. The dead paths known today are `ops/baselines/engine_product_words.tsv` and the `prose` and `studio-surface` globs.
- [Remote `mix prepush` needs sibling checkouts] → The canary skips with `skipped` when it cannot clone. The workflow's first run decides.
- [Machines without the `openspec` CLI fail] → That is the requirement. The error names the install command.

## Migration Plan

Land in one wave. The ledger reader accepts old `ok` rows. Rollback is a revert.

## Open Questions

- Is a GitLab mirror still alive? Task 3.1 answers, and it does not change what gets built.
