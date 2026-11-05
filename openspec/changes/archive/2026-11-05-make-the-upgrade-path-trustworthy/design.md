## Context

See proposal.md, Why. The facts the design rests on, read at `f5c3f40f`:

- `mix lagrange.upgrade` is `Mix.Tasks.Lagrange.Upgrade` in `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`. Its moduledoc says so itself: "The task runs from the pinned framework, so a fix to it applies only after the pin has moved past that fix once." The upgraders already run as child `mix <package>.upgrade` processes after `deps.get` (`:132`), so they load the new ref's code. The task's own steps do not: the lock following (`follow_lock/1`, `:146`), the restated check (`restated/1`, `:203`), the step order and the restore are the pinned ref's.
- Reelsberry's `d44c8ec` (Move the Lagrange pin to de1debdb) records it: "The task at 29ab4a74 lacks that refresh, so the pin moved with deps.update lagrange and deps.get, and the task then ran with --from 29ab4a74." Reelsberry's merge `26dc762` on `integrate/all-proposals` ran `--from 12c6dfb6` the same way.
- The upgrade's package set is `packages/1` (`:308`): a regex, `\blagrange_[a-z0-9_]+\b`, over the raw text of the product's `mix.exs` files and each package's `mix.exs` at the new ref. The gate's set is `LagrangeGen.RestatedDeps.Check.findings/1` (`restated_deps/check.ex:18`): every resolved dependency whose directory holds an `api.snapshot`.
- The two sets differ in two ways. The regex reads comments and strings: Reelsberry's `apps/reelsberry_web/mix.exs:41` is a comment naming `lagrange_admin_kit`, so the upgrade adds that kit and reports `phoenix_live_dashboard` at `:42`, while the gate never resolves the kit and says nothing. The regex also misses packages without the prefix: `live_optimistic`, `gatehouse` and `gatehouse_openspec` hold an `api.snapshot` and are in the gate's set only. Measured with a script that runs `RestatedDeps.restatements/2` over Reelsberry's tree with each set.
- `packages/1` also chooses the upgraders and the commit message, so a comment can add a package's upgrader to a bump.
- Mix loads a path dependency declared with `env: Mix.env()` in the caller's environment, and drops that package's `only: :test` dependencies outside `test`. `lagrange_web_kit` declares `{:lazy_html, ">= 0.1.0", only: :test}`. Reelsberry's `b256ec5` removed its own `lazy_html` line, so a `dev` `mix deps.get` leaves it out and the first `mix test` stops on an unavailable dependency. `Gatehouse.Gates.fix_env/2`'s comment names the same class: locks "of dependencies that only the test environment resolves".
- Measured in this worktree: `MIX_ENV=test mix deps.loadpaths` takes 1.7 s on a complete checkout, and `mix do deps.get + deps.loadpaths` 4.7 s. An unconditional fetch costs about 3 s per run.

## Goals / Non-Goals

**Goals:** one run of `mix lagrange.upgrade <ref>` is right the first time; the gate and the bump say the same thing about one line; a fresh checkout's first test run passes.

**Non-Goals:** loading the new ref's code into the running VM; changing which dependencies a product must name.

## Decisions

### D1. The parent moves the pin, and the child finishes the bump

When the pin moves (`old != new`), the running task writes the pin, follows the new ref's lock, runs `deps.update lagrange` and `deps.get`, then runs `mix lagrange.upgrade <new> --from <from> --handed-off` as a child with the same environment the upgraders get. The child finds the pin already at `<new>`, skips the pin step, and runs every other step from the new ref's code: the lock following again, the restated check, the upgraders, the playbook, the skills, `precommit` and the message. Each repeated fetch step is a no-op when the parent's fetch already converged.

`--handed-off` tells the child to leave the restore to the parent. The parent holds the old `mix.exs` and `mix.lock` in memory, and restores them and runs `deps.get` when the child exits non-zero. With `--json`, the parent parses the child's `{"steps": [...]}` and prints one document, its own steps first. The parent hands off only when the new ref's task source accepts `--handed-off`, read with `git show` the way the task already reads upgraders. A bump to an older ref runs in one VM as today.

The pre-pin restated check stays in the parent, so a restated pin still stops the bump with nothing written (`platform/FR-105/S4`). The child runs the check again with the new ref's rule and restores on a failure.

Alternatives. Compile the new ref's task from `git show` into the running VM: rejected, because it depends on `LagrangeGen.RestatedDeps` and `LagrangeApp.Env` at the new ref, which the VM holds at the old one. Build the new ref's `lagrange_gen` in a scratch checkout before the pin: rejected, a second build of `igniter` and its tree per bump. The child restoring from files the parent writes: rejected for now, a file contract between two versions of the task where an in-memory copy does the job.

### D2. One package rule, two readers

`LagrangeGen.RestatedDeps.framework/2` takes the product root and a reader, a function from a package name to `{:ok, mix_exs_source}` or `:error` that also answers whether the package holds an `api.snapshot`. It seeds from the dependency names `declared/1` already parses out of the product's `deps` bodies, keeps each name the reader marks as a package, and follows each package's own declared dependencies the same way. Comments and strings are never read.

The gate's reader reads the resolved dependency directories the product compiles against (`Mix.Project.deps_paths/0`). The upgrade's reader reads `packages/<name>/` at the new ref with `git show`. The reader is the only difference, and it is the ref. `packages/1` in the task becomes `Map.keys/1` of the same map, so the upgraders and the message follow too.

Alternative: the gate reads the pinned ref with `git show` as well. Rejected: a generated app vendors its packages under `vendor/` with no git checkout, and the resolved directories are what the gate's other steps read.

### D3. The aliases fetch what the lock names

A generated app's `mix.exs` gets a private `fetch_locked/1`. It lists the entries of `mix.lock` whose directory under `Mix.Project.deps_path/0` is missing, and when there are any it runs `Mix.Task.run("deps.get")`. The `test`, `precommit` and `prepush` aliases call it first, so it runs in the alias's preferred environment, `test`. A complete checkout pays one directory check per lock entry.

The step lives in `mix.exs` because a dependency's task cannot run before Mix's dependency check, which is what fails. Task 3.1 confirms this on a fixture before the rest is built. The kernel's upgrade adds the function and the alias entries to an existing product, keyed to the commit that adds them, as `gate_restated_deps/1` does for the gate step.

Alternatives. An unconditional `deps.get` first in each alias: rejected, about 3 s on every `mix test`. The `setup` alias: rejected, because a fresh worktree is set up with a plain `mix deps.get`, and `setup` runs in `dev`. A doc note: rejected, the same miss recurs in the next worktree.

### Reuse record

| Candidate | Verdict |
|---|---|
| `LagrangeGen.RestatedDeps.declared/1` | Adopted as the parser for the seeds and the closure. |
| `Gatehouse.Graph.Surface.packages/1` and its `api.snapshot` marker | Adopted as the definition of a Lagrange package, through the reader. |
| `Mix.Tasks.Lagrange.Upgrade.restore/6` | Adopted for the parent's restore after a failed child. |
| `Gatehouse.Gates.fix_env/2` (the task reruns itself in another environment) | Adopted as the precedent for a task running itself again as a child. |
| `Mix.Tasks.Lagrange.Upgrade.step/4` and `child_env/0` | Adopted for the child's command and environment. |
| `Lagrange.Product.Upgrade.gate/2` | Adopted for keying the kernel's alias step to a commit; it edits `.gatehouse.exs`, so the alias edit is a sibling. |
| `Igniter.Project.TaskAliases` | Adopted for prefixing the aliases. |
| `Gatehouse.Maintain` (runs `mix deps.get` when the lock changed) | Rejected: it runs as a dependency task, after the check that fails. |

### Enforcement

| Rule | Mechanism |
|---|---|
| The new ref's task finishes a bump | `platform/FR-130` scenarios in `lagrange_upgrade_test.exs`, over a fixture framework whose new ref's task differs |
| One package set | Both callers go through `framework/2`; `packages/1`'s regex is deleted; `platform/FR-131/S3` is a property over generated trees |
| The test entry fetches | The generator's golden `mix.exs`, and the kernel's upgrade step for existing products |

## Risks / Trade-offs

- [The parent's own code is still the pinned ref's] → It does only the pin, the fetch and the restore, which are small and stable. Everything a later change is likely to touch runs in the child.
- [The bump onto this change runs the old task] → The proposal says so. That one bump still ends with `--from`, as today.
- [A stale `mix.lock` entry makes `fetch_locked/1` fetch on every run] → `deps.get` does not fetch an unused entry, so the check stays true until `deps.unlock --unused`, which the `deps.unlock` gate step already fails on.
- [The gate's set moves from resolution to declarations] → A package resolved through a non-Lagrange dependency would leave the set. None exists today, and the property in `FR-131/S3` compares the two on generated trees.
- [Igniter rewrites a string alias as a list] → The upgrade test reads the result back and runs the alias.

## Migration Plan

Additive. Each product takes the aliases and the shared rule at its next bump, and the bump after that is the first that hands off. Rollback is the previous pin.
