## Context

Axonn and Reelsberry build, test and deploy on Lagrange. Five pieces of
their build glue restate what the framework already knows: the checkout
path, the migration layers, the release's commit and seeds, the sandbox
boot file, and the variables that are required in `:prod`. The proposal's
table cites each piece. This change moves each piece into the package
that owns the knowledge. A product then deletes its copy or keeps it,
and no gate refuses either choice.

## Goals / Non-Goals

**Goals:**

- One way to reach a kit's assets, which follows `LAGRANGE_PATH` the way
  dependency resolution does.
- Rollback, status and codegen over the same layer list that migrate
  uses.
- A starter release that passes `release.sh`'s COMMIT check.
- A prod config test that survives a pin adding a required row.

**Non-Goals:** the ones in the proposal.

## Decisions

### D1. Config uses `Mix.Project.deps_paths()`; only CSS needs a written file

A path dependency's directory is already resolved by Mix, through
`lagrange/1` and `LAGRANGE_PATH`, by the time config is read. The starter
relies on this for its dotenv import
(`packages/lagrange_kernel/priv/templates/starter/config/config.exs:2`).
Config therefore needs no new code. esbuild's `--alias`, `NODE_PATH` and
the live-reload directories use the lookup directly.

Tailwind's `@source` is a static string in CSS, so no config value can
reach it. `mix lagrange_web_kit.sources` writes one line per Lagrange
dependency whose `lib/` holds a template, and `app.css` imports that
file. The task picks packages by their content (a `.heex` file, or a
`~H` in a `.ex` file), not by a table. A new kit needs no framework edit.
A source line covers the package's whole `lib/`. Axonn narrows its own
line to `lib/lagrange_web`. The difference costs Tailwind a few more
files to scan and changes no output class.

The file is written only when its content changes. This keeps a dev
watcher quiet and keeps `assets.stale` (`testing/FR-1184`) from seeing a
rebuild that changed nothing.

Rejected:

- An `@import "lagrange_web_kit/sources.css"` resolved through
  `NODE_PATH`. Tailwind's resolver does not promise to read `NODE_PATH`,
  and the import would still need the kit's directory.
- A checked-in sources file with a relative path. It is the
  `deps/lagrange` literal again.

### D2. Wiring reads two more file kinds

`Lagrange.Product.Wiring.file_findings/2` scans `.ex` and `.exs` sources
only (`@code`), and only for `lagrange.exs`. A new clause reads
`config/*.exs` for a `LAGRANGE_PATH` read or a `deps/lagrange/packages`
string, and `**/assets/**/*.css`, skipping `node_modules`, for the same
string. Each finding names the replacement. This is the enforcement half
of `platform/FR-079`, which already confines the checkout to `mix.exs`.

### D3. Three tasks reuse `Migrations.paths/1`

`mix lagrange.rollback` and `mix lagrange.migrations` follow
`Mix.Tasks.Lagrange.Migrate`: `@requirements ["app.config"]`, the repo
from `Lagrange.Platform.Release.repo/0`, and `paths/1`. They then call
`Mix.Task.run("ecto.rollback" | "ecto.migrations", flags ++ args)`.
Ecto accepts a repeated `--migrations-path`.

`mix lagrange.codegen` takes the layer list from the same function. For
each directory it finds the owning app by walking up to its `mix.exs`,
and reads that app's `ash_domains`. It then calls the `ash.codegen` task
module directly, as Axonn does, so an `ash.codegen` alias that points to
`lagrange.codegen` does not recurse.

A layer under `Mix.Project.deps_path()` gets `--check`. A write there
would vanish on the next fetch and would belong in the Lagrange
repository anyway. A layer under `LAGRANGE_PATH` is the author's own
checkout, so it is written, which keeps Axonn's present behaviour.

An extension whose `migrations_path/0` is `nil` has nowhere of its own to
write, so its domains join the product layer. Hosting is one such
extension today.

Rejected: a `--layers` option. Nobody asked for a choice, and the path
already tells which case applies.

### D4. Release steps live in the kernel; the boot step lives in hosting

The kernel reads `COMMIT` (`Lagrange.Platform.Release.commit/1`), and
every product depends on the kernel, so the kernel's
`Lagrange.Platform.Release.Steps` writes it. The module sits under
`lib/mix/` with the kernel's Mix tasks, because a step takes a
`%Mix.Release{}`. `Lagrange.Platform.Release` keeps working with no Mix
loaded.

The variable comes before git. `release.sh` exports
`LAGRANGE_RELEASE_COMMIT` as the sha it checked out, and a build from an
exported tree inside another repository would otherwise name that
repository's HEAD. This reverses Axonn's order. When both are set they
agree on every host build, so behaviour does not change there.

The sandbox boot is needed only by a product that runs BEAM sandboxes, so
it lives in `lagrange_hosting` with that package's install step. The
step's body is Axonn's, moved unchanged.

Rejected: the boot step in the kernel. It would ship a hosting concern to
every product.

Axonn's release step also writes a `LAGRANGE_COMMIT` file, the framework
checkout's commit from `lagrange_commit/0`
(`axonn@3c750c545:mix.exs:137-160`), and nothing in Axonn or Lagrange reads
it. Adoption deletes the writer and the file with
it (task 5.3), and Axonn's `COMMIT` then takes the variable before git as
`deployment/FR-517/S1` grades.

### D5. The example env is a reading of the Names table

`Lagrange.Product.Names.rows/1` already holds each registered row's
variable, `required_in:` and default. `example_env/2` filters those rows
and maps each one to its `example:` or to the placeholder, a Base64
string of 48 zero bytes, which is 64 characters. Rows that need another
shape declare `example:`:

- `DATABASE_URL`;
- `LAGRANGE_SECRET_KEY` and the other 32-byte keys;
- `LAGRANGE_IDENTITY_FROM`;
- `LAGRANGE_BASE_URL`.

The test kit cannot call the kernel, because it has no kernel dependency.
The product test therefore makes the call and hands the map to
`with_env/1`. `Product.Runtime` reads through `Lagrange.Env`, so the
test can stay `async: true` when it calls `Runtime.config/2` directly. A
test that runs `Config.Reader.read!/2` on `runtime.exs` reads the OS
environment and stays `async: false`, as Axonn's tests are today.

The guard against a new required row with no working example is a test
in `lagrange_hosting`. Hosting's dependencies reach every package that
declares a row required in `:prod` today. The Lagrange root has no suite
of its own. `lagrange_admin_kit` sits outside hosting's dependencies, and
it declares no such row. An admin-kit row would need the same test in
the admin kit's suite.

Rejected: a `prod_env:` tag in the test kit. The kit would need to reach
the kernel at run time, and the tag would hide which product's rows it
read.

## Reuse record

| Need | Reused | New |
|---|---|---|
| Kit path in config | `Mix.Project.deps_paths/0`, `lagrange/1` | none |
| Kit path in CSS | Tailwind `@import` | `mix lagrange_web_kit.sources` |
| Finding the path forms | `Lagrange.Product.Wiring.file_findings/2` | two clauses |
| Layer list | `Lagrange.Platform.Migrations.paths/1` | three thin tasks |
| COMMIT | `Lagrange.Platform.Release.commit/1`, `release.sh` | one step module |
| Sandbox boot | Axonn's step, moved | none |
| Prod env | `Lagrange.Product.Names.rows/1`, `LagrangeTestKit.Env.with_env/1` | `example:` key, `example_env/2` |

## Risks / Trade-offs

- A `deps_paths()` lookup in an umbrella root may not see a child's
  dependency (Assumption). Task 1.1 checks it first. If the lookup fails,
  the root config joins `packages/<name>` to the root pin's own entry,
  `Mix.Project.deps_paths()[:lagrange]`. That entry follows
  `LAGRANGE_PATH` once the pin is written as `lagrange_source/1`
  (`platform/FR-271`).
- A gitignored sources file is missing on a fresh clone until
  `assets.setup` or `assets.build` runs, and Tailwind then fails on the
  import. `gatehouse.prepare` (`prepare-every-loop-host-clone-the-same-way`)
  runs `assets.build`, and `mix setup` runs `assets.setup`.
- `declare-a-products-lagrange-deps-in-one-call` changes the starter's
  dependency lines through `Lagrange.Platform.Starter`. This change adds
  `releases:` to the template's `project/0`. The two touch different
  lines.

## Migration Plan

1. The framework tasks land. Nothing in a product changes.
2. Each product moves its pin, deletes its glue, and runs
   `mix lagrange_web_kit.sources` once per app (tasks 5.1, 5.2).
3. There is nothing to roll back in a product: the deleted glue is
   restorable from git, and the framework forms coexist with it.

## Open Questions

None.
