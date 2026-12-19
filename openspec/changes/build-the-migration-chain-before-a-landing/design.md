## Evidence

- `~/manual/lanes-1218/rsmigfix-1219.report` on gate@178, findings 1 and 4:
  RESHER commit bb269e9cd reordered the tenant keys of
  `priv/repo/migrations/20261217194840_add_budgets.exs` and
  `20261218120000_add_tax_kinds.exs` after the landing.
- `~/manual/lanes-1218/launch.sh` seeds `_build/as-ACCOUNT` with
  `cp -a _build/ENV`; this lane's own root held 53 dangling links,
  `_build/as-dev3bel/test/lib/gatehouse/priv -> ../../../../packages/gatehouse/priv` among them.
- `ops/lib/ship.ex` ran `mix compile` and the static steps before the push,
  nothing that migrates.

## Decisions

- D1: What counts as a migration. A changed path matching
  `priv/repo/*migrations/NNN_name.exs`, the convention of
  `Gatehouse.Tests.Locks`. Its project is the directory above `priv/repo/`,
  checked only when it has `test/test_helper.exs`. A `.gatehouse.exs` key
  was skipped: no repository declares other paths.
- D2: How the chain is built. `MIX_ENV=test mix test --exclude test` in the
  project. Its test helper (`LagrangeTestKit.start`/`start_platform`) builds
  the template from the whole chain on the kit's server, and no test runs.
  `--only TAG` was rejected because Mix fails a run where `--only` matches
  nothing.
- D3: Naming the migration. The template build raises inside the migration's
  `change/0`, so the stack names the file. The red quotes the first
  `priv/repo/*migrations/*.exs` path of the output and the output's last 20
  lines.
- D4: Build root links. The repair goes in the SessionStart hook, which runs
  for every lane session as the session's account and with its
  `MIX_BUILD_ROOT`, however the root was seeded. It is the same rule as the
  turn script's (`coding-loop/FR-10191`), so a root repaired by one is left
  alone by the other.

## Forward review

### Related changes

`let-every-pool-account-work-a-slot-and-a-lane` (`coding-loop/FR-10191`)
repoints a build root's links in the loop's turn script; this change does
the same in the SessionStart hook, for lanes started outside the loop.
`admit-a-modify-on-a-table-the-migration-creates` checks single migrations
against Ash's generator; this change builds the merged chain. No other open
change touches `Ops.Ship` or `session-start.sh`.

### Options

Two-way door: each part is undone by a revert. The guard could have run in
`Gatehouse.OpenSpec.Land` too, but that landing already runs the whole
prepush, which builds the template. A dedicated migrate task was rejected:
the test helper already holds each project's repos, roles and world.

### Load and time budget

Only a branch that changes migrations pays: one test VM start, the compile of
its test files and one template build (seconds for a reused template, about a
minute for a new one on the RESHER chain). The hook adds one `find -type l`
over the build root per session.

### Complexity

Three private functions in `Ops.Ship`; eleven shell lines in the hook.

### Resource bounds

One chain build per project the branch touches; one walk of one build root.

### Recursion and re-entry

A built template is reused by name (`testing/FR-019`), so landing again
does not rebuild it. A repointed link resolves, so the next session skips it.

### Failure and degraded mode

A test server the landing host cannot reach makes the branch red with the
kit's message, and the next branch goes on. A link with no counterpart in
the checkout stays as it is.

### Security and tenancy

The chain builds on the kit's scratch server, never a product database. The
hook writes only under the checkout's own `_build`.

### Public interface

None new: `mix lagrange.ship`'s output gains a red line; the hook's
behaviour is internal.

### Observability

The red names the project, the migration file and the output's last lines;
the full output goes to the landing's stdout.

### Second and third step

A product that lands with its own command could call the same chain build
before its push. The turn script's relink (`coding-loop/FR-10191`) could be
dropped once every turn's session runs the hook.
