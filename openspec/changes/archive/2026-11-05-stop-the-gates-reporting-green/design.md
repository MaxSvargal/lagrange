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

### D10. A report-only check may say it could not look

`testing/FR-924` as first written fails any check that could not reach its verdict. That contradicts `testing/FR-295`, where a product that cannot be fetched never blocks, and `testing/FR-297`, where an unreachable advisory feed is reported. So the requirement fails a check that blocks, and holds a report-only check to `warned` or `skipped`. `deps.audit` keeps its reported feed outage, now `warned`.

### D11. The workflow leaves PostgreSQL to the test kit

D3 planned a `services:` entry. The test kit already starts PostgreSQL in Docker from `services.env` (`testing/FR-019`), and a runner has Docker, so a service would restate the pin `deployment/FR-053` keeps in one place and would run a path no laptop runs. The workflow has no `services:`. The canary clones without credentials, so a private product is `skipped` on the remote run, and it stays covered by the local push.

### D12. The mirror question answered no

The only remote is GitHub. `gh api repos/GravitinoUp/lagrange` says `mirror_url: null`, `/hooks` is empty, and the repository holds no GitLab remote or setting. So `.gitlab-ci.yml` goes, and `ci/gate.gitlab-ci.yml` with it, since it was only included from there: neither Axonn's nor Reelsberry's pipeline includes it. `deployment/FR-025` moves to the workflow in the same wave.

### D13. Hook paths must be relative and inside

`testing/FR-925` as first written called a path outside "that checkout's packages" a finding. That flags `.githooks`, Lagrange's own right answer, and `deps/gatehouse/priv/githooks`, a product's. The rule is that the path is relative and stays inside the checkout. An absolute path into the checkout itself is a finding too, since `core.hooksPath` is shared by every linked worktree.

### D14. The rule's reach, and the one file it leaves async

The task named two tests. The rule found seven async modules that commit: three in the engine (`agent_run_stranded` too, whose `@tag :committing` sits on one property), hosting's `concurrent_allocation`, two test kit examples, and kernel's `committing_tenant`. The engine and hosting tests move to `async: false`. `testing/FR-083/S1` grades a committing test running beside an async sandboxed one, so kernel's file stays async, and the kit's two examples stay async because the kit's promoted rule holds every example async and nothing in its repo reads across tenants. Those three are the `async_commit` seam's rows, and `testing/FR-926` says so. The rule reads the AST per innermost module, because that file holds two modules and a comment naming a tag is not a tag. It looks at the helpers by name, `@moduletag`/`@tag :committing`, `Sandbox.mode(_, :auto)` and `{:shared, _}`, `Sandbox.checkout(_, sandbox: false)` and `unboxed_run`. A test whose helper lives in its case template is out of its reach.

### D15. What the first remote run found

Run 41357716927 failed at the starter's `host.converge --syntax-check`, with `couldn't resolve module/action 'ansible.posix.mount'`. `LagrangeHost.Tools` installs the pinned collections beside the playbook, and only a product's own `ansible.cfg` told Ansible to read them, so a starter worked only on a laptop whose `~/.ansible/collections` already held them. `LagrangeHost.converge` now sets `ANSIBLE_COLLECTIONS_PATH` to where `Tools` installs. An empty `ANSIBLE_HOME` reproduces the failure locally and passes with the fix.

The same run spent 83 minutes before the test lanes on the runner's four CPUs (`boundary.packages` 4021s, `sobelow` 2315s, `packages compile alone` 2047s, overlapping), so `timeout-minutes` goes from 90 to 350. Each run costs hours of a private repository's Actions minutes, and whether the pull request trigger is worth that is the owner's call. Rejected: a laptop-sized self-hosted runner, since 0 are registered and the point is enforcement that does not need a laptop.

### D16. The volume leak is the starter's database

`Ops.Starter.boot!` ran the Postgres image with `--rm` and removed it with `docker rm -f`, and a removal that beats the exit keeps the volume the image declares at `/var/lib/postgresql`. Of the 57 dangling anonymous volumes on the machine, 55 hold a database named `my_product_dev` and 2 are empty. The starter's database now lives on tmpfs, as the test kit's does, so it has no volume to leak even when the process dies, and the removal says `-v`. `testing/FR-933` holds every `docker rm` to `-v`, so the test kit's shared server and the Molecule container moved too, though neither was the source. Existing volumes stay until their owner removes them.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Gates.attempt/2` | Extended. A second runner is rejected. |
| `Gatehouse.Bookkeeping.stale/3` | Adopted for the dead-path check where a file already uses it. |
| `gatehouse.githooks` | Extended with `--check`, and Axonn's hand-rolled install goes in `keep-one-copy-of-the-tooling`. |
| `testing/FR-295` | Kept. `warned` is how it reports. |
| `.gitlab-ci.yml` | Its commands move to the workflow. |

### D17. What the second remote run found

Run 41366424474 passed every step but `affected`, and the failures fall in two groups.

Three are this change's. `dead_paths` failed a new project on the kinds the installer writes, whose ratchets the project has yet to grow, so `Bookkeeping.default_kinds/0` is out of its reach and a kind a project wrote itself stays in. Moving the kit's examples off async broke the kit's promoted rule, which D14 now answers. `testing/FR-305/S4` meets D6: what a product checkout holds is reported, and a report is `{:warned, _}`.

The rest are what the runner lacked. `bwrap` and `pg_dump` 18 install from apt, and Ubuntu 24.04 needs its restriction on unprivileged user namespaces lifted for bubblewrap to run. The object store was a hole that no laptop shows, since Lagrange's own tests had been reaching a product's development Garage on 9002. `ops/scripts/test-object-store.sh` starts one from the pin in `services.env`, on ports Docker picks and credentials it makes, and prints the `LAGRANGE_OBJECTS_*` lines that `Lagrange.Storage.Objects`' test configuration and `LagrangeTestKit.Bucket` read. A service row would restate the pin, as in D11.

Two tests are corrected for what they measured. A checkpoint costs 30 KiB on Linux where APFS costs 16, because ext4 and overlay give each new object fan-out directory a block: 452 KiB for the first 15 and 340 KiB for the next 15 after 45 more, on an empty repository under the alpine image, against 29.9 on the runner. `@bound_kib_per_commit` follows it to 36, with the reading in its comment, as the test's own failure message asks. `a step that starts after nothing` gave the held step a 100ms wait against a 100ms `refute_receive`, so a slow runner timed the step out and released the next one; the held step now waits for the test.

### D18. What the third complete remote run found

Run 41381636904 at `e831a727` passed every step but `affected`, and only `lagrange_model_access` failed there, six tests, all first run on Linux because `bwrap` is now installed. The macOS suite takes `sandbox-exec` paths and has never reached them.

Four are tests that measured the wrong thing. One needs a `claude` on `PATH`, so it now resolves `sh`, which is a link on Debian as well. One expected `/bin/sleep` in the argv where a confined launch carries the file the kernel executes, so it now matches both spellings, as `delegated_confinement_test.exs` already does. One tied `--group` to `cgroups_available?/0`, and the launch emits it when `cgroup_base/0` names a base, which needs delegated controllers as well. The last is `socat`, which the workflow now installs.

Two compared the launch's env by binary names, and MuonTrap's validation turns it into charlists, so the check for `CLAUDE_CODE_BUBBLEWRAP` read nothing and its macOS branch passed on an empty list. Corrected, it failed on macOS as well and showed a defect. A caller's `CLAUDE_CODE_BUBBLEWRAP=1` reached the child, which tells the CLI to skip its own sandboxing where bubblewrap is not confining it. `Env.invocation_env/2` now drops the name from a caller's set, as it does for every name the platform pins.

### D19. The workflow waits for a green run

Run 41393032881 at `0436aba4` passed every step but `affected`, where `delegated_cancellation_test.exs:131` failed and failed its retry. The earlier run passed that test on the same code, and macOS passes it. Its cause is not established.

A workflow that has never been green must not put a failing check on `main`, so it triggers on `workflow_dispatch` only until task 3.1 finishes. `.gitlab-ci.yml` and `ci/gate.gitlab-ci.yml` return, because 3.1 has not met its condition. `testing/FR-925/S1` and `deployment/FR-025/S2` keep the target state in the delta, and their tests assert what holds today until 3.1 restores them.

### D20. A stale beam resolves no spec ref

Axonn's `_build` held the beams of about twenty apps it had deleted, and a step that puts every `_build/*/lib/*/ebin` on the code path made them loadable. `spec refs` then called two baseline rows resolved that no source defines. A loaded module now resolves only when its beam belongs to the project, one of its apps or one of its dependencies.

### D21. The canary syncs skills as an upgrade does

`mix lagrange.upgrade` runs `usage_rules.sync --yes` after the pin moves, and the canary did not, so a clone at the product's old skills failed `usage_rules` where an upgraded checkout passed. The canary now runs the same sync before `precommit --all` when `mix.exs` holds a `usage_rules:` config. Its `assets.stale` and `gettext` reds are not answered here: a fresh clone holds no built bundles, and the gettext difference was not traced.

### D22. The GitHub run is held back

The repository's owner declined GitHub CI on 2026-11-05 ("No. Not now."). So the workflow, `remote_enforcement_test.exs`, the workflow form of `ci_runs_the_gates_test.exs` and `ops/scripts/test-object-store.sh`, which only the runner calls, leave this change for the branch `lane/gates-ci`. `deployment/FR-025` and the remote half of `testing/FR-925` wait in `deferred.md`, and task 3.1 is deferred. D3, D11, D12, D15's second paragraph, D17 to D19 and the runner's half of tasks 6.3 and 6.5 record that work as it was done. What those runs found on Linux stays, because it holds on any machine: the converge's `ANSIBLE_COLLECTIONS_PATH`, the corrected launch and growth tests, and the dropped `CLAUDE_CODE_BUBBLEWRAP`. `.gitlab-ci.yml` and `ci/` stay, as D19 left them.

## Risks / Trade-offs


- [A run that was green turns red everywhere at once] → Task 2 lists every newly failing entry before it blocks. The dead paths known today are `ops/baselines/engine_product_words.tsv` and the `prose` and `studio-surface` globs.
- [Remote `mix prepush` needs sibling checkouts] → The canary skips with `skipped` when it cannot clone. The workflow's first run decides.
- [Machines without the `openspec` CLI fail] → That is the requirement. The error names the install command.

## Migration Plan

Land in one wave. The ledger reader accepts old `ok` rows. Rollback is a revert.

## Open Questions

- Is a GitLab mirror still alive? Task 3.1 answers, and it does not change what gets built.
