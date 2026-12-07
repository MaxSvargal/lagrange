## Context

`stop-a-push-that-breaks-a-product` added the removed-package refusal and
the Breaking report to `Ops.Canary`; `prepare-a-worktree-once-per-lock`
added `Ops.Lanes.prepare_deps/3` and shares the `SessionStart` hook's
stamp. Both lanes recorded the gaps this change closes (debt register
items 49 to 56). Each was checked on `main` at ebcf892d before it was
written here; the proposal cites the lines.

## Decisions

### D1. The cache key names the range, not only the products

`Ops.Canary.stamp/1` becomes `"<base>..<head>;" <> <product heads>`,
with `base` from the same `base/1` the refusal reads. A stamp without a
base (no upstream, no `origin/main`) is `nil`, which already means "do
not reuse" to the step runner. Alternative: drop the cache for the
`canary` step (rejected: an unchanged range would refetch and rebuild
every product on every `prepush`).

### D2. A product's projects are what Mix would load

`named_deps/1` reads the root `mix.exs` with `Code.string_to_quoted/2`,
takes a literal `apps_path:` from its `project/0` keyword list, and adds
`<apps_path>/*/mix.exs`. Nothing else is read. An `apps_path` that is not
a literal string is read as `"apps"`, Mix's default, and the report says
so. Alternative: run `mix` in the product to list its projects (rejected:
it needs the product's deps, which the check exists to avoid).

### D3. One fetch, kept for the run

`Ops.Canary.report/1` fetches each product once into
`tmp/canary/<product>` and passes the checkout map to both `removed/2`
and the build. A fetch failure marks the product unchecked for both.

### D4. Shipped files come from the package's own declaration

`shipped?/2` reads the package's `package: [files:]` through the same AST
reader as D2. Without it, the default is `lib/`, `priv/`, `config/` and
`mix.exs`; Hex's own default list adds README, LICENSE and CHANGELOG
files, which ship text, not behaviour, and stay out.

### D5. The background steps get a session of their own

`session-start.sh` starts the subshell through `setsid` when it is on the
PATH (Linux) and through `perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV'`
otherwise (macOS ships perl and no `setsid`). `trap '' HUP` stays as a
second guard. Alternative: `nohup` (rejected: it ignores HUP only and
keeps the process group, so a `SIGTERM` to the group still stops it).

### D6. The root project is not needed to prepare deps

The first entry of the root `precommit`, `prepush` and `gatehouse.step`
aliases becomes a function defined in `mix.exs` that clones missing
dependency directories from the main checkout and runs `deps.get` when
`deps/` is missing or empty. An alias function runs before Mix loads
dependency paths, so it works in a worktree with no `deps/`. The clone
code moves from `Ops.Lanes` into `ops/scripts/prepare_deps.exs`, which
both the alias (through `Code.require_file/1`) and `Ops.Lanes.prepare/2`
use. Alternative: have the git hooks run a shell script first (rejected:
`mix precommit` typed by hand would still fail).

### D7. The stamp lists steps

The stamp's text becomes `<lock hash> <env> <step>,<step>,...`. A stamp
in the old two-field form reads as naming no step, so the first session
after the change prepares fully once.

### D8. `ops` reads the test kit's connection count without a compile-time call

`ops/mix.exs` declares `lagrange_test_kit` (`only: [:dev, :test],
runtime: false`) when `ops/layers.exs` allows the edge; otherwise
`db_connections/0` reads `max_connections` from the test kit's server
settings file at run time. The task decides by running the layers step.

## Reuse record

- `Ops.Canary.base/1`, `fetch/3`, `deps_in/1` and `breaking_added?/3`
  (`ops/lib/canary.ex`): reused, not copied.
- `Gatehouse` step `inputs:` caching (`ops/lib/gates.ex`): the cache stays;
  only its key widens.
- `Ops.Lanes.prepare_deps/3` and `lock_stamp/1` (`ops/lib/lanes.ex`): the
  clone and the stamp move to one script both callers load.
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh`:
  edited in place.
- Considered: `Mix.Project.in_project/4` for D2 (rejected: loads the
  product's config and deps).

## Enforcement

Each requirement is graded by the tests the contract names: fixture git
repositories and fixture products in `ops/test`, and the session-start
script test in `gatehouse_openspec`. `mix prepush` runs them.

## Risks / Trade-offs

- **perl may leave macOS.** If it does, D5 falls back to `trap '' HUP`
  alone and the hook's context says the steps are not detached.
- **An alias function in `mix.exs` is code outside `lib/`.** It is kept
  to one `Code.require_file/1` call so the logic stays in a tested script.

## Open Questions

None.
