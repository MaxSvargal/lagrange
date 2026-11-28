## Context

See proposal.md, Why. The current shape, read on `server/main` at
`56e74905a`:

- `Gatehouse.Config` holds `@keys`, 43 top-level names
  (`packages/gatehouse/lib/gatehouse/config.ex:12-55`). `read/1` runs
  `Code.eval_file/1` on each call (`packages/gatehouse/lib/gatehouse/config.ex:402-411`), and `get/3` and
  `section/2` call `read/1`, so one run evaluates the file once per
  lookup. `validate/1` calls `Keyword.validate!/2` on the top level only,
  and skips even that when an extension is not loaded
  (`packages/gatehouse/lib/gatehouse/config.ex:414-419`).
- `Gatehouse.Config.Section` is the extension behaviour: `key/0`,
  `validate/1`, optional `paths/0` and `handback/3`
  (`packages/gatehouse/lib/gatehouse/config/section.ex`). Its two
  implementations validate their own sections with `Keyword.validate!/2`:
  `Gatehouse.OpenSpec` (`open_spec.ex:52-55`) and `Lagrange.Loop.Config`
  (`packages/lagrange_loop/lib/lagrange/loop/config.ex:154-158` and five nested sections at `:215`, `:295`, `:313`,
  `:324`, `:408`). Nothing validates a gatehouse-owned section.
- `Gatehouse.Config.env/1` exists and reads through the test override
  first (`packages/gatehouse/lib/gatehouse/config.ex:82-88`), but most reads bypass it. The comment at
  `packages/gatehouse/lib/gatehouse/config.ex:65-72` lists about 20 test seams in the `:overrides` keyword.
- `./.gatehouse.exs:136-137` exempts `packages/gatehouse/lib/**/*.ex` from
  the package-surface environment rule.
- `heavy:` is read by `Gatehouse.HeavyRun.Seat` (`heavy_run/seat.ex:431`),
  `heavy_run:` by `Gatehouse.HeavyRun.DockerDisk`
  (`heavy_run/docker_disk.ex:5`, `:29`).
- `sessions:`, `prices:` and `prices_as_of:` are read by
  `Gatehouse.OpenSpec.Sessions` (`open_spec/sessions.ex:98`, `:114-117`),
  a module of `gatehouse_openspec`. `lagrange_loop` depends on
  `gatehouse_openspec` (`packages/lagrange_loop/mix.exs:52`), not the
  other way.
- Machine facts: `./.gatehouse.exs:232` (Mac seat from `:os.type()`),
  `:202` (`handback: [host: "dev1@130.17.17.61", ...]`), `:298`
  (`consumer_roots`). The remote default `"server"` is repeated in
  `handback.ex:350`, `heavy_run/remote.ex:250`, `open_spec.ex:48`,
  `open_spec/lane_push.ex:14` and `priv/mix/gate_slot.exs:801`; the port
  `47_047` in `heavy_run.ex:23` and `priv/mix/gate_slot.exs:37`.
- `mix gatehouse.seat.install` already exists: it registers the main
  checkout in `~/.config/lagrange/seat-repos` and installs the daily prune
  agent (`testing/FR-1342`, `lib/mix/tasks/gatehouse.seat.install.ex`).
- Hooks read the file as text: `priv/githooks/pre-commit:21`,
  `priv/githooks/commit-msg-text:13`. `mix gatehouse.base` prints the
  resolved base and its source (`testing/FR-1216`), but the hooks do not
  call it.

## Goals / Non-Goals

**Goals:** every knob has one declaration with a type, a default and a
doc; every variable that changes a run is a declared row; anyone can ask
for a value and its source; a hook reads a resolved value; two runs with
different settings never share a verdict; no machine fact in a
repository.

**Non-Goals:** see proposal.md. Also: no change to what any setting does,
only where it is declared and read.

## Decisions

### D1. Schemas in `Keyword.validate!/2` shape, extended, not NimbleOptions

A schema is a keyword of `key: [type:, default:, doc:, verdict: boolean]`
declared by a `schema/0` callback of `Gatehouse.Config.Section`, which
gatehouse's own section modules implement too (`Gatehouse.HeavyRun.Seat`
for `heavy`, `Gatehouse.Handback` for `handback`, and so on).
`Gatehouse.Config.Schema` (new, about 150 lines) validates nested keys and
the types `:boolean`, `:integer`, `:string`, `:atom`, `{:in, list}`,
`{:list, type}`, `:keyword` with a sub-schema, and `{:custom, fun}`.

Alternative: NimbleOptions. It does exactly this and more. It is not a
dependency of `gatehouse` (`packages/gatehouse/mix.exs` deps: `boundary`,
`igniter` optional, test and dev only), and every product would load it
before its own deps compile. Not adopted for that reason; the schema
shape matches NimbleOptions' keys (`type`, `default`, `doc`), so a later
switch is a module swap. Switch if: the hand-written validator passes 300
lines.

Enforcement: `Gatehouse.Config.validate/1` calls each section's schema; a
section with no schema is a compile-time error in the registry of
sections (`Gatehouse.Config.sections/0`), and a test lists every key of
`@keys` with its owning module.

### D2. One read per run

`Gatehouse.Config.read/1` caches the validated settings in
`:persistent_term` keyed by the root and the file's mtime and size. A
change to the file between two reads of one run is read again. Tests
that write `.gatehouse.exs` pass through the same key, so no test seam is
added. Enforcement: `gates/FR-036/S4`.

### D3. The override table is data in `Gatehouse.Config.Env`

`Gatehouse.Config.Env` (new) holds the rows as a list of maps, one per
variable: `name`, `setting` (a key path) or `signal` (a free name such as
`:actor` or `:in_hook`), `type`, `doc`, `set_by` (`:any`, `:person` or
`:test`). An extension adds rows through an optional `env/0` callback of
`Gatehouse.Config.Section`, so `Lagrange.Loop.Config` declares the
`LAGRANGE_*` rows it reads. `Gatehouse.Config.env/1` raises on a name no
row holds. The rules registry (`declare-every-rule-in-one-registry`) and
the actor binding (`know-who-drives-the-loop`) read this table; neither
keeps a list of its own.

The `:overrides` test seams stay as they are; they are not environment
variables. A test seam that is a variable (`GATEHOUSE_HEAVY_WAIT_MS`, the
`GATEHOUSE_CHEAP_*` pair) becomes a `set_by: :test` row.

Enforcement: the package-surface step loses the gatehouse exemption and
allows `System.get_env` only in `Gatehouse.Config.Env`; `gates/FR-037/S3`.

### D4. Precedence: default, file, seat, environment

A value resolves in that order, later wins. The source of the winning
value is kept beside it, which `mix gatehouse.config` prints and the run
header uses. A per-machine fact sits after the file so a seat can carry
it, and a variable after the seat so a person's one-off run can still
override it.

### D5. `config.json` beside `verdicts.jsonl`

The file goes to `<git-common-dir>/gatehouse/config.json`, the directory
`Gatehouse.Verdicts.path/1` already uses, so every linked worktree reads
one file. It holds the resolved settings, not the source, so a hook
needs no Elixir to read `base` or `trunk`: `sed` on one known JSON key of
a file we write is a parse of our own format, not of Elixir source. The
`sources` digests let a hook say "stale: run mix setup" instead of using
an old value. Alternative: hooks call `mix gatehouse.config KEY`. Kept as
the fallback the hook change uses when the file is stale; not the main
path, as it boots mix for each hook (MEASURED later in task 3.1, see
Load and time budget).

### D6. The fingerprint holds only settings that change a verdict

A schema entry has `verdict: true` when its value can change a pass to a
fail (for example `base`, `gates.keep_going`, a check's level) and
`false` when it changes only output or timing (`heavy.wait_ms`, a log
path). The fingerprint is the first 12 hex of the SHA-256 of the sorted
`key=value` list of non-default `verdict: true` settings, `default` when
the list is empty. Alternative: fingerprint every setting. Not adopted: a
log path change would void every recorded pass.

### D7. Session accounting goes to the `openspec` section

`sessions`, `prices` and `prices_as_of` move to `openspec: [sessions:,
prices:, prices_as_of:]`, validated by `Gatehouse.OpenSpec`, because
`Gatehouse.OpenSpec.Sessions` reads them and `gatehouse_openspec` cannot
depend on `lagrange_loop`. The plan put them under the loop's section;
the layering does not allow a lower package to read a key a higher one
validates. `loop:` already is the loop's validated section and stays.
Alternative considered: move `Gatehouse.OpenSpec.Sessions` into
`lagrange_loop`. Not adopted here: `mix gatehouse.sessions` and
`mix gatehouse.metrics` are used without the loop; a later change may
move both.

### D8. The seat file extends the seat directory that exists

`~/.config/lagrange/` already holds `seat-repos` (`testing/FR-1342`). The
seat file `seat.exs` goes beside it, and `mix gatehouse.seat.install`
gains `--host`, `--seat`, `--handback-host`, `--handback-path`,
`--remote` and `--consumer-root` (repeatable). The `lagrange_host` role
runs the same task on a host. Keys the seat file may hold are a schema
of their own; a repository value for one fails (`gates/FR-042/S2`).
Alternative: `~/.config/gatehouse/seat.exs` as the review proposed. Not
adopted: two config directories for one seat.

Enforcement: the seat-only keys are listed in the seat schema;
`Gatehouse.Config.validate/1` refuses them in `.gatehouse.exs`.

### D9. Old keys fail with their new path

A renamed key fails rather than being read under both names, so no
second mechanism lives on. The failure text names the new path and is
the fix line (`gates/FR-041`). Lagrange's own `.gatehouse.exs` moves in
the same task.

## Reuse record

- `Gatehouse.Config.Section` (`key/0`, `validate/1`): adopted and
  extended with `schema/0` and `env/0`.
- `Keyword.validate!/2`, used by both extensions: adopted as the top-level
  check; the schema adds nested keys and types.
- NimbleOptions 1.2.0, present in `mix.lock` through `finch`, `mdex` and
  `backpex`: considered, not adopted (D1).
- `Gatehouse.Config.env/1` and `child_env/0`: adopted as the one read
  path; the table is added in front.
- `Gatehouse.Verdicts.path/1` (the common git directory): adopted for
  `config.json`.
- `mix gatehouse.base` (`testing/FR-1216`): kept; it becomes
  `mix gatehouse.config base` with the same output, and its module calls
  the new task.
- `mix gatehouse.seat.install` and `~/.config/lagrange/seat-repos`
  (`testing/FR-1342`): adopted and extended (D8).
- `tie-a-recorded-test-pass-to-the-lane-environment` (`testing/FR-1179`,
  the runtime environment in a recorded test pass): related; its key
  covers the Erlang and Elixir versions, this fingerprint covers
  settings. Both go into the verdict key of `record-one-verdict-per-tree`.

## Risks / Trade-offs

- [A product's existing section has a key the new schema does not know]
  -> The read fails with the known keys; the pin bump that brings this
  change lists the renames in the CHANGELOG `Breaking` entry.
- [A variable a person uses today is not in the table] -> The first run
  raises naming it; task 1.2 builds the table from a grep of every read,
  so no current variable is missed.
- [Cache key by mtime misses a same-second edit] -> The key adds the
  size and the inode; a test writes twice in one second.

## Migration Plan

One landing. Lagrange's `.gatehouse.exs` moves its keys in the same
commit as the schemas. The seat file is written on the Mac and on dev1 by
`mix gatehouse.seat.install` before the landing that removes
`handback: [host:]` from the repository; until then the hand-back reads
nil and runs its heavy tiers locally, which is slower but correct.
Rollback: revert; no stored data changes shape except `config.json`,
which nothing reads until `install-git-hooks-from-gatehouse-only`.

## Forward review

### Related changes

`mix gatehouse.openspec.related "gatehouse settings schema environment
override config explain seat"`: `testing/FR-1342` (seat prune, extended
by D8), `route-heavy-runs-to-the-seat-that-finishes-first` (reads the
seat; it keeps reading through `Gatehouse.Config`), `run-the-cheap-stage-before-a-seat-wait`
(reads `GATEHOUSE_CHEAP_*`; those become rows),
`tie-a-recorded-test-pass-to-the-lane-environment` (see Reuse record).
Plan owners: `know-who-drives-the-loop` refuses by actor,
`declare-every-rule-in-one-registry` reads the table,
`install-git-hooks-from-gatehouse-only` reads `config.json`,
`record-one-verdict-per-tree` keys on the fingerprint.
`drop-the-axonn-defaults-from-the-shell` and task 2.2 of
`close-the-ratchet-and-surface-follow-ups` are related and not
superseded.

### Options

One-way door: the `.gatehouse.exs` key paths and the variable names are
a public interface of every product's config.

Criteria, in order: one declaration per knob; no new dependency in
every product; the least churn for products.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Schemas on `Gatehouse.Config.Section` with a small validator (chosen) | 2 to 4 lane-days | one schema entry per new key | validator gaps | about 600 |
| NimbleOptions schemas | same, plus a dependency in every product | same | dependency drift | about 500 |
| Keep validation per extension only, add docs | 1 lane-day | every product reads source to find a knob | typos stay silent | about 100 |

Switch if: the validator passes 300 lines or needs a feature NimbleOptions
has, then swap it for NimbleOptions behind the same callback.

### Load and time budget

A read today evaluates the file on each `Config.get/3`; with D2 one run
evaluates it once. Validation of about 60 keys and 80 table rows is
under a millisecond. `--write` adds one file write per `mix setup`. The
fingerprint is one SHA-256 per run.

### Complexity

O(keys + rows) per read; 43 top-level keys and 82 variables today.

### Resource bounds

One `:persistent_term` entry per root, replaced on change. One JSON file
per checkout. No process.

### Recursion and re-entry

`.gatehouse.exs` may call `System.get_env/2` itself (RESHER's base). That
read is the product's own and not routed through the table; the resolved
value is what `config.json` holds. A gate run that commits (`GATEHOUSE_IN_HOOK`)
reads the same cached settings.

### Failure and degraded mode

A bad file fails every gate task with the key path, which is the point. A
missing seat file reads nil for its keys and the features degrade to
local runs. A stale `config.json` is named by `--fresh`.

### Security and tenancy

The seat file holds host names and paths, no secrets; it is written with
mode 0600. `config.json` holds resolved settings and is not committed.
No tenant data.

### Public interface

New: `mix gatehouse.config`, the `schema/0` and `env/0` callbacks, the
seat file, `config.json`, the `settings` field in verdict and ledger
rows. Changed: renamed keys fail with their new path. Compatible:
`Gatehouse.Config.get/3` and `section/2` keep their signatures;
`mix gatehouse.base` keeps its output.

### Observability

The run header's `settings:` line; `mix gatehouse.config` lists every
non-default value. Alarm: a run header naming an ignored test seam.

### Second and third step

`know-who-drives-the-loop` refuses `set_by: :person` rows for agent and
runner actors. `declare-every-rule-in-one-registry` prints the rows a
rule depends on in `mix gatehouse.rules --env`. At 10x keys the schema
docs generate the settings reference page.

### Grounding

- `packages/gatehouse/lib/gatehouse/config.ex:12-55`, `:64-71`, `:81-87`,
  `:144-170`.
- `packages/gatehouse/lib/gatehouse/config/section.ex`.
- `./.gatehouse.exs:136-137`, `:197-202`, `:298`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions.ex:98`,
  `:114-117`.
- `packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex:5`, `:29`;
  `heavy_run/seat.ex:431`.
- `packages/gatehouse/priv/githooks/pre-commit:21`,
  `commit-msg-text:13`.
- The variable count: `grep -rhoE '(GATEHOUSE|LAGRANGE)_[A-Z0-9_]+'` over
  `packages/gatehouse*/lib`, `packages/gatehouse/priv`,
  `packages/lagrange_loop/lib`, `ops/lib` and `mix.exs`, sorted unique:
  82 names on `56e74905a`.
- Review findings closed: gates review F7, F8, F9; rules review F11 and
  the variable half of F14.
