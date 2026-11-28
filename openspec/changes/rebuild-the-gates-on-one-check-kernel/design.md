## Context

See proposal.md, "Why". All counts below were taken on origin/main
266418863 on 2026-11-15 with the command shown, unless marked
"inventory". Inventory figures come from the orchestrator's survey and
were not recounted here.

| Mechanism | Today | How counted |
|---|---|---|
| `Gatehouse.Check` implementers | 50 | `git grep -l "@behaviour Gatehouse.Check"` |
| Step definitions that set `check:` | 6 (3 in `ops/lib/gates.ex`, 3 in `Gatehouse.Steps`) | `git grep -n "check: "` |
| `spec_check/3` steps, none with `check:` | 28 | `git grep -c 'spec_check("' ops/lib/gates.ex` |
| OpenSpec check lists | 2, and they diverge: `Freeze`, `DesignBytes` and `GraderRefs` appear only in `Gatehouse.OpenSpec.checks/0`, while `Lessons` and `Citations` appear only in `Ops.Gates.list(:openspec_check)` | `comm` of the two module lists |
| Static step classes | 40 entries written by hand in `@classes` | `ops/lib/gates.ex:26` |
| Finding shapes | 8 | inventory. `Gatehouse.Finding`, the SourceRules `%{file,line,message}` map and `Gatehouse.Review.Finding` were confirmed. |
| `--json` text re-parsing | 3 regexes (`@at`, `@listed`, `@named`) | `packages/gatehouse/lib/mix/tasks/gatehouse.run.ex:24-27` |
| Gate libs calling `Path.wildcard` | 70 files | `git grep -l` over `packages/gatehouse*/lib`, `ops/lib` |
| Gate libs calling `git ls-files` | 21 files | same |
| Private `defp wildcard` | 6 | `git grep -n "defp wildcard"` |
| Ceiling, baseline and TSV files outside `openspec/` | 129 | `git ls-files` filter |
| Private ceiling loaders | 10 | inventory. `PackageSurface.parse/1` and `CompileConnected.parse/1` were confirmed. |
| Lowerers | 6 | inventory |
| Allowance formats | 10+ | inventory. `ops/seams.exs`, `deps.accepted`, 7 `.sobelow-skips.tsv` files and `ops/baselines/framework_vocabulary.tsv` were confirmed. |
| RESHER duplicates | `ResherGates.Files`, `Readonly`, `Ceilings`, `Approve`. `precommit` is a Mix alias list. | `git -C resher grep` on its `main` |

`Gatehouse.Step` already has `check:`, `paths:`, `inputs`, `scope:` and
`guards:`. `Gatehouse.Bookkeeping` already has the row syntax with
`change:`, `owner:`, `until:` and `forced:` annotations, a kinds table,
bands and a merge driver. `Gatehouse.Bookkeeping.Lower` already lowers
rows on green, and `Gatehouse.Bookkeeping.Raises` already decides raises.
The kernel adds no second copy of any of these. It makes them the only
path.

## Goals / Non-Goals

**Goals:** after the last wave, adding a rule takes one module, one
registration in a pack and one `CheckCase` file. It never takes a new
parser, walker, finding map, lowerer or list entry.

**Non-Goals:** no parallel kernel next to `Gatehouse.Check`. No behaviour
change to a check while it migrates, except stale rows, which fail. No
new scheduler.

## Decisions

### D1. Evolve `Gatehouse.Check`; do not add a second behaviour

Two optional callbacks are added. `meta/0` returns
`%Gatehouse.Check.Meta{}` with these fields:

- `id`: a stable string. It defaults to today's step name.
- `group`: `:platform`, `:openspec`, `:package`, `:product` or `:nursery`.
- `level`: `:error`, `:warning` or `:note`.
- `inputs`: `{:paths, globs}`, `:graph`, `:diff` or `:repo`.
- `effect`: `:reads`, `:writes` or `:alone`. This is today's `@classes`
  value.
- `options`: a NimbleOptions schema.
- `config_key`: the check's key in `.gatehouse.exs`.
- `fixable`: `:safe`, `:unsafe` or `false`.
- `explain`: a doc anchor.
- `guards`: as today.

`run(ctx, opts)` returns `[Gatehouse.Finding.t()]`. Its default calls
`findings(ctx.root)`, so the 50 implementers compile and behave unchanged.
Their default meta comes from the module name with group `:legacy`.
`blocking?/0` maps onto `level`.

NimbleOptions is already in `mix.lock`, so this adds no dependency.

Alternatives rejected:

- A new `Gatehouse.Rule` behaviour. It would give two kernels for 50
  checks, which is the problem this change exists to fix.
- `Credo.Check` as the kernel, as Credo does it. Credo checks are
  per-file Elixir AST, but our checks read TSVs, the OpenSpec tree, git
  and the compile graph.
- Metadata as module attributes read by a macro. A function is easier to
  test and can depend on the project's settings.

This follows the "rule metadata plus pure run" pattern of Credo, ESLint
`meta`, Ruff codes and Clippy groups.

### D2. A registry derives the lists

`Gatehouse.Checks.registry(settings)` returns the checks of the selected
packs (D8). Everything that lists checks reads it:

- `Gatehouse.Gates` derives one `%Step{}` per check: name `meta.id`,
  `check:` set, `paths:` from the inputs, and the class from `effect`.
- `Ops.Gates.classes/0` becomes a query over the registry, and the hand
  table goes.
- `Gatehouse.OpenSpec.checks/0` and `Ops.Gates.list(:openspec_check)`
  both become `registry |> group(:openspec)`, so one list remains.

Steps that are not checks keep their `%Step{}` until the legacy adapter
wraps them (D9). These are `compile`, `format`, the suites and `canary`.

Renamed ids go through `Gatehouse.Checks.Deprecated`, a map from old id
to new id. Clippy and Ruff keep stable codes the same way.

The two lists differ today. They become their union, and a check that
fails on `main` enters at level `note` until its own fix lands (see
"Taken without the owner").

### D3. One finding, SARIF-shaped

`Gatehouse.Finding` keeps `rule`, `file`, `line`, `message`, `blocking`
and `advisory`, and gains these fields:

- `level`
- `region`: end line and columns
- `fingerprint`
- `baseline_state`: `:new`, `:unchanged` or `:absent`
- `suppressions`: the ledger rows that matched
- `fix`: `%{safety, description, edits}`
- `help`: the doc anchor. This covers the "finding names its standard"
  idea of `catalogue-product-standards-with-ratcheted-seams`.
- `properties`

`blocking` and `advisory` are derived from `level` and kept for the
callers that read them.

The fingerprint is the sha256 of four parts: the rule id, the path, the
offending line with whitespace collapsed, and the finding's index among
identical lines in the same file. The line number is not part of it.
This is the approach of PHPStan and ESLint bulk suppressions. A check
can override it with `fingerprint/1` over a semantic key such as a
module name. A `nil` fingerprint falls back to a per-path count.

During migration, `Gatehouse.Finding.from/2` turns the seven other
shapes into findings at the adapter boundary. The reinvention ratchet
(D12) counts each call to it.

Rejected: SARIF JSON maps as the internal value. They are verbose, and
SARIF is an output format, so it is written at the edge.

### D4. Emitters, not re-parsing

`Gatehouse.Emit.Text`, `.Agent`, `.Json` and `.Sarif` take a run's
results, which are `{step, verdict, [Finding]}`.

`mix gatehouse.run --json` and `mix gatehouse.step --format json` both
use `Emit.Json`. The three regexes leave `gatehouse.run.ex` and go into
the legacy adapter (D9), the only remaining place where printed text
becomes findings. They are deleted with the last legacy step that prints
findings as text.

SARIF output is validated in tests against the 2.1.0 schema, which is
vendored under `test/fixtures`. No runtime dependency is added.

### D5. One ledger: config states the rule, the ledger excuses a violation

This rule splits the ten-plus allowance formats in two:

- **What a rule covers stays in check options**, validated by the
  check's schema. Examples: `readonly:` globs, `text:` scripts, `layers`.
- **A row that excuses an existing violation is a ledger row**, in
  `Gatehouse.Bookkeeping` row syntax with the annotations of
  `give-every-ratchet-an-owner-and-an-end` (`owner:`, `until:`), plus
  `reason:`. Examples: text allow globs, `prompt_names` allows,
  `@shebang_allow`, `ops/seams.exs`, the hand-parsed TSVs,
  `framework_vocabulary.tsv`.

Ledger files keep their paths. Each path is declared in the Bookkeeping
kinds table with its check id and kind (`:exemption`, `:baseline` or
`:ceiling`), so the merge driver, `mix gatehouse.limits` and the debt
check already cover it. A new check's rows go to `ops/ledger/<id>.tsv`.

Formats that a tool owns, Sobelow's `.sobelow-skips.tsv` and
`deps.accepted`, stay in the tool's own format. The kinds table gives
each of them an owner and an end date, and the adapter reports their
stale entries.

Rejected: one single ledger file. It would conflict on every lane's
merge, the very conflict that the per-file merge driver exists to
avoid.

### D6. Shrink-only baselines and one lowerer

The baseline semantics are those of FR-1283: PHPStan `reportUnmatched`,
ESLint prune, ArchUnit `FreezingArchRule` and Psalm `update-baseline`.

`Gatehouse.Bookkeeping.Lower` becomes the only lowerer. It removes
stale exemptions and fixed baseline entries, and sets ceilings to their
measure plus the kind's band from `budget-the-ratchets-with-headroom`.
A check that measures exposes `measure(ctx)`. The six lowerers become
`measure/1` implementations, or are deleted.

A write refuses to create or grow a row when `CI` or `GATEHOUSE_LOOP` is
set. A raise still goes only through `Bookkeeping.Raises` and its
`Ratchet-Raise:` decision. Betterer handles metric ceilings the same
way.

The text check gets a fingerprinted baseline per file. A new Cyrillic
line in a file that holds allowed lines is then new, which closes the gap
that made products write their own lints.

### D7. One run context, keyed passes

`Gatehouse.Check.Context` is built once per gate run in the gate's VM.
It holds:

- `root` and `settings`
- `base`: `Gatehouse.Base`, resolved once
- `files`: one `git ls-files` listing, indexed by directory prefix. This
  is `scan-the-repository-once-per-gate-run`.
- `changed`: `Gatehouse.ChangedFiles`, computed once
- `touched`: `Gatehouse.Touched`
- `graph`: the xref graph, loaded lazily
- `cache`

Passes are keyed as in `cache-a-step-pass-by-its-inputs`: step id, the
contents of the declared inputs, and the check's build, plus a hash of
the check's options. The key then depends on the input kind:

- `:graph` inputs are keyed on the compile manifest digest. ESLint warns
  that a per-file cache is wrong for rules that read across files.
- `:diff` inputs are keyed on the diff.
- `:repo` inputs have no key.

`{:paths, _}` checks that declare `per_file: true` reuse
`Gatehouse.SourceCache` per file. This is the Nx `inputs` and Turborepo
hashing model. A key that a full run contradicts is dropped and recorded
in the catch ledger, as in FR-1187.

The other pass records are histories of tests and trees, not check
caches, and they stay: the verdict record, the test pass store and
`verification/FR-069`.

### D8. Packs

A pack is a module, `use Gatehouse.Pack`, that lists check modules with
their default levels:

- `Gatehouse.Packs.Platform` ships in `gatehouse`.
- `Gatehouse.OpenSpec.Pack` ships in `gatehouse_openspec`.
- Each package that ships rules has its own pack, for example the Ash
  rules of `ship-more-ash-way-source-rules`.
- A product's pack lives in the product.

`.gatehouse.exs` gains `checks: [packs: [...], levels: %{id => level}]`.
Every existing per-check key, such as `text:`, `readonly:` or
`bookkeeping:`, becomes that check's `config_key` and keeps working. An
unknown key, or an option the schema rejects, is a finding and never a
crash: it names the key and the accepted options, so the person's run
goes on.

`Gatehouse.Preset` (`ship-a-product-gate-preset`) becomes the platform
pack plus the product defaults. No package names a product, because
packs take modules.

RESHER's duplicates map onto the packs as follows:

- `ResherGates.Files` becomes `ctx.files` and `ctx.changed`.
- `Readonly` becomes `Gatehouse.Readonly` with RESHER's globs as options.
- `Ceilings`' raise detection becomes `Bookkeeping.Raises`.
- The dash and comment lints become `text` options from
  `let-a-product-configure-its-text-and-source-rules`.
- `cleanroom` becomes a RESHER pack check.
- The alias lists become registry steps.

The RESHER edits are a RESHER change. Wave 4 ships the seams and a canary
parity test.

### D9. Adapters, legacy first

`Gatehouse.Check.Legacy.wrap(step)` turns any `%Step{}` into a check:

- id = step name
- inputs = `{:paths, step.paths}`, or `:repo` when there are none
- effect from today's `@classes`
- `run/2` calls `step.run`, maps `:ok`, `{:warned, text}` and a raise to
  findings using the D4 regexes, and always carries the step's `fix`

Wave 0 wraps every step. Every step then has a `check:`, and `mix
gatehouse.step` lists findings for all of them.

The other adapters:

- **Boundary** (already a dependency): maps the compiler diagnostics.
- **Credo**: an optional dependency. It is the host for the per-file AST
  rules that `run-fewer-quieter-gates-within-a-budget` moves to Credo.
- **ast-grep**: optional and in the nursery. It runs YAML rules when the
  binary is present, and gives one advisory finding when it is not.

Semgrep (Elixir support is Pro-only) and CodeQL (no Elixir) were
rejected.

### D10. The open changes

| Change | Relation | Where it lands |
|---|---|---|
| `scan-the-repository-once-per-gate-run` | Absorbed. Its FR-1055 listing is `ctx.files`, and FR-1056 is a text-check task. | Wave 1 |
| `cache-a-step-pass-by-its-inputs` | Absorbed. FR-1186 and FR-1187 are the D7 key. | Wave 1 |
| `schedule-the-debt-before-its-dates` | Absorbed. The 30-day warning and the cliff report are lowerer and ledger output. | Wave 2 |
| `let-a-product-configure-its-text-and-source-rules` | Absorbed. FR-1223..1225 are option schemas. | Wave 4 |
| `catalogue-product-standards-with-ratcheted-seams` | **Superseded.** Its catalogue, seams and ceilings would add a third ledger. Check metadata (D1), the ledger (D5) and `Finding.help` (D3) cover it. Its FR-1256 and FR-1257 also collide with `count-ash-builder-calls-in-the-package-surface`. | Withdrawn |
| `give-every-ratchet-an-owner-and-an-end` (8/10) | Built on. It defines the ledger row shape and lands first. | Before wave 2 |
| `budget-the-ratchets-with-headroom` (13/17) | Built on. It defines the band semantics. | Before wave 2 |
| `pay-down-the-ratchet-rows`, `close-the-ratchet-and-surface-follow-ups`, `tighten-ratchets-and-produce-derived-files`, `ratchet-product-lines-per-declaration` | Built on. Their rows and kinds join the kinds table. | Any |
| `ship-a-product-gate-preset` (6/9) | Built on. The preset becomes the platform pack. | Wave 4 |
| `run-the-read-only-gate-steps-side-by-side`, `run-the-read-only-gate-steps-beside-the-writers`, `run-the-gate-steps-beside-the-suites` | Built on. `effect` replaces their hand table. | Wave 0 |
| `make-the-gates-agree`, `skip-a-precommit-the-tree-already-passed`, `derive-gate-records-on-the-proven-tree` | Built on. Verdicts stay keyed by tree. | Any |
| `fail-a-gate-in-seconds-on-a-missing-input` | Built on. Declared inputs generalise its preflight. | Wave 1 |
| `run-fewer-quieter-gates-within-a-budget` | Built on. Its step budget counts registry entries, its quiet output is `Emit.Text`, and its Credo step is the D9 adapter. | Wave 5 |
| `give-every-repository-one-gate-ladder-and-lane-worker` | Built on. Rungs select groups. Its `ladder.tsv` must be a ledger ceiling kind, not a parser of its own (D12 catches one). | Any |
| `schedule-gate-work-by-measured-cost`, `spend-a-gates-wall-time-on-its-idle-cores` | Built on. Scheduling is unchanged, and pass lookup uses the D7 key. | Any |
| `report-every-failure-in-one-run` | Built on. Its failure report reads findings. | Any |
| `end-every-gate-warning`, `ship-more-ash-way-source-rules`, `keep-repository-text-in-english`, `keep-the-gates-honest-where-lanes-found-them`, `catch-on-commit-what-the-push-catches`, `steady-the-commit-and-push-gates`, `count-ash-builder-calls-in-the-package-surface` | Built on. These are checks that migrate, or check fixes. Landed before wave 3 they migrate there; after it they are written as kernel checks. | Wave 3 |
| `declare-the-public-surface-in-one-place`, `state-the-public-surface` | Built on. They are the Boundary adapter's targets and must land before it. | Before wave 5 |
| `turn-each-fixed-failure-into-a-guard`, `mark-a-change-that-touches-a-guard` | Built on. A `Guard:` line may name a check id. | Any |
| `keep-one-flake-ledger-and-owned-quarantines` | Unrelated. It is an event history (proposal Non-Goals). | n/a |
| `fit-every-package-under-its-complexity-ceiling`, `bring-the-other-specs-under-their-bytes-ceilings`, `check-only-the-diffs-rehearsals-at-commit`, `unify-the-platform-command-line` | Unrelated. They change data or the command line. | n/a |

The brief listed `run-a-gates-cheap-tier-first`, but no such change
exists on origin/main.

An absorbed change keeps its ids and scenarios. The wave lane implements
its tasks on the kernel seams, and the change archives when that wave
lands. No ids move.

### D11. CheckCase and the nursery

`use Gatehouse.CheckCase, check: Mod` provides three macros:

- `valid name, files: %{...}`
- `invalid name, files: %{...}, findings: [...]`
- `fixed name, files: ..., golden: dir`

This follows ESLint `RuleTester` valid/invalid/output. Fixture files may
instead carry `# expect: <rule-id>` and `# ok: <rule-id>` annotations,
like Semgrep's `ruleid` and `ok`.

A meta-check, `check_cases`, joins the registry with the test modules
tagged `@moduletag check: id`.

A nursery check reports at level `note`. `Gatehouse.Report`'s monthly
report gains an effective false-positive share per check, measured as
findings later suppressed or ignored over findings reported. A nursery
check under 10% for a full window is proposed for promotion, and a
promoted check over 10% is proposed for demotion. This follows Google
Tricorder. The report proposes these moves and never applies them.

### D12. The reinvention guard

A check called `kernel_bypass` runs in the platform pack, with inputs
`{:paths, ["packages/*/lib/**", "ops/lib/**"]}`. Per package it counts
these patterns:

- `defp wildcard`
- `Path.wildcard(` outside `Gatehouse.Glob` and `Check.Context`
- `"ls-files"` outside `Check.Context`
- a `File.read` of a `*.tsv`, `*.ceiling` or `*.baseline` path outside
  `Gatehouse.Bookkeeping`
- `detail:` finding maps
- `Gatehouse.Finding.from/2` calls
- registry steps still wrapped by `Legacy`
- alias-list steps

Each count is a ceiling row of kind `:ceiling` with `ratchet: :down`.
Its first rows are written in wave 0 from the measured counts. Wave 0
does not reach zero, and the rows only fall.

### D13. Amendment 2026-11-18: the declaration owns the step

Grounding, checked on `server/main` `56e74905a`:

- `ops/lib/gates.ex:19-20` hold `@build_writers` and `@off_the_chain`,
  `:24-67` the 40-entry `@classes` map, `:68-78` `@slotted`, `:877` the
  `fan_out/1` pass that rewrites `needs` and `after` after the list is built,
  and `:923-937` the name-keyed patches `fail_late_deprecations/1` and
  `all_scope/1` applied to `prepush` only.
- `packages/gatehouse/lib/gatehouse/gates.ex:125-134` (`waits/1`) adds the
  step listed before as an edge when `after` is `nil`.
- `ops/baselines/memory.tsv` (10 rows, "Peak MB per gate step") and
  `ops/baselines/step_inputs.tsv` (15 rows, every one ending `2027-03-01`)
  are keyed by step name.
- `packages/gatehouse/lib/gatehouse/step.ex:2-37` documents six ways to say
  what a step reads: `paths:`, `scope:`, `plan:`, `reads:`, `tree:` and
  `inputs`.

`%Gatehouse.Check.Meta{}` (D1) gains `class` (the D1 `effect`, renamed to
the word the gate table already prints), `slot`, `memory_mb`, `budget_s`,
`needs`, `args` per rung, `skip` and `ledger` (D18), and `inputs` takes the
shape of D14. The legacy adapter (D9) fills them for a wrapped step from the
step's own fields, never from a table keyed by its name: wave 0 moves each
`@classes`, `@slotted` and `memory.tsv` value onto the step it names, and the
tables are then deleted. `fan_out/1` goes: its edges become `needs` on the
steps that wait. `fail_late_deprecations/1` and `all_scope/1` become `args`
for the `prepush` rung on their checks.

`waits/1` reads `needs` only. A step that relied on its list position gets
an explicit `needs` in the same wave; the wave's parity test compares the
start order of every step with `main`'s.

This changes the input of the scheduler, not the scheduler: the Non-Goal "a
new runner or scheduler" stands.

Rejected: keep `@classes` as a fallback for undeclared steps. It is the
second place that F2 exists to remove; an undeclared field fails registry
build instead (`verification/FR-1315`).

### D14. Amendment: one inputs declaration

`inputs:` is `[content: globs, paths: globs, outside: fun | :graph, whole_tree: reason]`,
or the name of an input set a pack declares with `input_set :package_code,
content: [...]`. D1's `{:paths, globs}` becomes `paths:` (it already sets
the diff scope), `:graph` becomes `outside: :graph` keyed on the compile
manifest digest (D7), `:diff` is any declaration with globs, and `:repo`
becomes `whole_tree:` with its reason. `Gatehouse.Step`'s `scope:`, `plan:`,
`reads:`, `tree:` and `inputs` fields are deleted once wave 1 moves every
step onto `inputs:`; `Gatehouse.StepKey` and the diff planner read the one
field. A product's planner behind `scope:` stays as the function behind a
named input set.

This absorbs task 3.1 of `key-each-gate-step-on-its-own-inputs`
(`gates/FR-032`): instead of a `step_inputs:` baseline of undeclared steps,
an undeclared check fails registry build. `ops/baselines/step_inputs.tsv`,
the `:step_inputs` config key and `Gatehouse.Table.undeclared/2` are deleted
when the last of its 15 steps declares inputs. The scenarios of
`gates/FR-032` stay that change's; the supersede note in that change records
that they are met by `verification/FR-1316`.

### D15. Amendment: two levels, and skips with an end

The gate decision has two values, `:block` and `:report`. A finding's SARIF
level is derived: a blocking finding is `error`, a report-level one
`warning`, a nursery one `note` (D11). D1's three-value `level` and
`blocking?/0` map onto this. A `skip:` entry or a lowered level is a row
with `reason:`, `owner:` and `until:`, read and dated by the same
`Gatehouse.Bookkeeping` code that dates exemptions (D5), so "an expired
entry fails" has one implementation. The skip shape of
`Gatehouse.Gates.skips/1` (`packages/gatehouse/lib/gatehouse/gates.ex:827-837`, a name and a reason) gains
the two fields; an entry without them fails. Where a skip is set (keyword
`gates:`, a preset, a module gate) is `run-lagrange-on-the-framework-preset`'s;
this decision only fixes the entry and its expiry.

Rejected: a level per finding set by the check at run time. That is the
`prompt_names` pattern (`ops/lib/gates.ex:503-535`) the review found, where
"reports until a task lands" hides in a run function.

### D16. Amendment: the derived command, strict flags, `--explain`

A step's `command` is computed as `mix gatehouse.step <id>` plus its
declared `args` for the rung, so the closures with free-text commands such
as `"Ops.Gates.WorktreeCheck.run/1"` (`ops/lib/gates.ex:597-605`,
`:575-595`) become checks reachable by id. `mix gatehouse.step` parses with
`OptionParser.parse/2` `strict:` and today drops the invalid list
(`packages/gatehouse/lib/mix/tasks/gatehouse.step.ex:25`); the invalid list
now fails with exit 64. `--explain` prints `%Meta{}` plus the current key
from `Gatehouse.StepKey` and the ledger row count from
`Gatehouse.Bookkeeping`. `unify-the-platform-command-line` keeps the
command-line naming; this decision covers only the two gate tasks.

### D17. Amendment: `mix gatehouse.run RUNG --plan`

The plan is the scheduler's first pass with execution off: the same
`Gatehouse.Gates` code that decides `unaffected`, `cached` and `skip`
returns its decisions instead of starting steps, so the plan cannot drift
from the run. Rungs are today's gate names until
`give-every-repository-one-gate-ladder-and-lane-worker` declares them.

### D18. Amendment: ledgers and merge lines from declarations

A check's `ledger:` is `[kind: :ceiling | :baseline | :exemption, path:
path, owner: text, band: n]`, with `path` defaulting to
`ops/ledger/<id>.tsv` (D5). Grounding: the fixed names in
`packages/gatehouse/lib/gatehouse/complexity.ex:20`, `package_surface.ex:21-22`,
`packages/gatehouse/lib/gatehouse/steps.ex:16-17`, `sobelow.ex:20` and `packages/gatehouse/lib/gatehouse/lessons.ex:17`; the same files listed
again in `./.gatehouse.exs:71-112` (`kinds:`, `ratchets:`, `hints:`) and in
`.gitattributes:3-7`; and `Gatehouse.Bookkeeping.Attributes`
(`bookkeeping/attributes.ex`), a check that exists only to keep the last two
in step.

`Gatehouse.Bookkeeping` reads its kinds, ratchets and hints from the
registry. `Gatehouse.Githooks.install/2` writes the ledger merge lines
between `# BEGIN gatehouse generated` and `# END gatehouse generated` in
`.gitattributes`; lines outside the block (changelog unions, `tasks`,
`regenerate`) stay hand-written. The generated-files check of
`tighten-ratchets-and-produce-derived-files` (`testing/FR-1039`) compares the
block with a fresh render, so `Gatehouse.Bookkeeping.Attributes` and its
`bookkeeping.attributes` step are deleted. The writers that `testing/FR-1037`
runs at commit are the registry's checks with a `{:run, _}` fix and a
ledger, in place of a hand list.

Rejected: generating all of `.gitattributes`. Its non-ledger lines have no
check behind them, so a generator would need a second table.

### Reuse record

| Candidate | Adopted? | Why |
|---|---|---|
| `Gatehouse.Check`, `Gatehouse.Finding` | Yes, extended | 50 implementers already exist |
| `Gatehouse.Step` (`check:`, `paths:`, `inputs`) | Yes | It already carries every field the derived step needs |
| `Gatehouse.Bookkeeping`, `.Lower`, `.Raises`, `.Debt` | Yes, as the only loader, lowerer and raise path | Rows, annotations, bands and the merge driver already exist |
| `Gatehouse.Base`, `.ChangedFiles`, `.Touched` | Yes, called once from the context | They compute the right answers, but too often |
| `Gatehouse.Glob` | Yes | It is already the `paths:` matcher |
| `Gatehouse.SourceCache` | Yes, for per-file keys | Content-hash-per-file already exists |
| `Gatehouse.Tests.Store` (pass store) | Yes, a `checks` directory beside `steps` | It is what `cache-a-step-pass-by-its-inputs` chose |
| `Gatehouse.Preset`, `Gatehouse.Steps` | Yes, as the platform pack | They are the shipped default list |
| `Gatehouse.StepRun` `--format json` | Yes, moved to `Emit.Json` | It already prints file, line, message and fix |
| `Gatehouse.Report`, `Gatehouse.Catches` | Yes, for nursery shares and key misses | The catch ledger already records per-step outcomes |
| NimbleOptions | Yes | It is already in `mix.lock` |
| Boundary | Yes, via the adapter | It is already a compiler in every package |
| Credo | Optional dependency | `run-fewer-quieter-gates-within-a-budget` brings it in; the kernel does not |
| `Gatehouse.Review.Finding` | No; it maps to `Finding` through `from/2` | It is review output, not a gate finding, so it converts at the edge |
| `Gatehouse.StepKey`, the diff planner | Yes, reading the one `inputs:` field | They already compute the key and the plan; only their input changes (D14) |
| `Gatehouse.Gates.skips/1` | Yes, extended with `owner:` and `until:` | It is the only skip reader with a reason today (D15) |
| `Gatehouse.Githooks.install/2`, `Gatehouse.MergeDrivers` | Yes, as the writer of the generated block | They already write the hooks and the driver config (D18) |
| `Gatehouse.Bookkeeping.Attributes` | No, deleted | Nothing is left to keep in step once the lines are generated |
| `Gatehouse.Table` `step_inputs:` rule | No, deleted | Registry build refuses an undeclared check (D14) |
| `Gatehouse.Memory` | Yes, reading `memory_mb` | It already compares a step's peak with a budget; the budget moves into the declaration |
| Semgrep, CodeQL | No | Semgrep's Elixir support is Pro-only, and CodeQL has no Elixir |
| A SARIF library | No | Writing SARIF is a small map, and a schema fixture tests it |

### Enforcement

- FR-1280 and FR-1281 are enforced by the registry-derived step list and
  by the `check_cases` meta-check.
- FR-1282 to FR-1284 are enforced by the stale and expiry findings of
  the ledger loader, and by the CI refusal to write.
- FR-1285 is enforced by the `kernel_bypass` counts for `ls-files` and
  base diffs.
- FR-1286 is enforced by schema validation of each `config_key`.
- FR-1287 is enforced by the wave parity tests.
- FR-1289 is enforced by its own ceiling rows.
- FR-1315 and FR-1316 are enforced by registry build, which runs before
  any step of every gate and fails on a missing field, a name-keyed table
  or an undeclared input, and by a `kernel_bypass` count of
  `Gatehouse.Step` fields outside `inputs:`.
- FR-1317 is enforced by the ledger loader's expiry and owner findings,
  shared with FR-1282.
- FR-1318 is enforced by `OptionParser` `strict:` with the invalid list
  turned into exit 64, and by a registry test that every step's command
  equals its derived form.
- FR-1319 is enforced by computing the plan with the run's own scheduler.
- FR-1320 is enforced by the generated-files check of `testing/FR-1039`
  over the `.gitattributes` block and by an unowned-ledger finding.

### Taken without the owner

Each of these is recorded here and repeated in the hand-back.

- **The diverging OpenSpec lists.** Run their union. A check that fails
  on `main` enters at `note`.
- **Absorbed changes keep their ids.** The person adds
  `depends_on: [rebuild-the-gates-on-one-check-kernel]` to the four
  absorbed changes at approval.
- **`catalogue-product-standards-with-ratcheted-seams` is withdrawn.**
- **Ledger files keep their paths.**
- **Tool-owned skip files keep their format.**

## Risks / Trade-offs

- **Too big to land at once.** Mitigation: strangler order. The legacy
  adapter makes wave 0 change nothing observable. Each wave lands alone,
  with a parity test comparing every migrated check's findings to
  `main`'s output.
- **Fingerprints churn when formatting changes.** Mitigation:
  whitespace is collapsed, there is a count fallback, and semantic keys
  are available through `fingerprint/1`. Existing path-keyed rows keep
  their keys and gain fingerprints only when the lowerer rewrites them.
- **Products break on new validation.** Mitigation: every existing key
  keeps working, and a rejected key gives a finding, never a crash. The
  canary runs Axonn, Reelsberry and RESHER at every wave.
- **Wall time grows from the indirection.** Mitigation: the run context
  and the keys should cut it. Each wave records precommit and prepush
  wall time as `MEASURED` in `docs/agents/measurements.md`, on one
  machine, before and after. A wave that adds more than 5% fixes it
  before landing.
- **Collisions with the 33 open changes.** Mitigation: D10 sequencing,
  the `depends_on` additions, and one lane per wave per group.
- **The bypass ratchet flags legitimate uses**, for example
  `Path.wildcard` in a generator. Mitigation: its inputs cover gate code
  only, and an exception is a ledger exemption with a reason, owner and
  end date.

## Migration Plan

| Wave | Content | Exit counts, measured and recorded | Parallel lanes |
|---|---|---|---|
| 0 Seam | D1 callbacks, D3 fields, D2 registry, D9 legacy adapter, D4 emitters, D11 kit, D12 first rows | Steps with `check:`: 6 to all. OpenSpec lists: 2 to 1. `--json` regexes in `gatehouse.run.ex`: 3 to 0. `@classes` entries by hand: 40 to 0. | 0.1 first, then 0.2 to 0.6 side by side |
| 1 Context | D7 context and keys. Absorbs scan-once and cache-by-inputs. | Gate files calling `ls-files`: 21 to at most 2. `defp wildcard`: 6 to 0. Changed-file computations: 1 per run. | 1.1, then 1.2 and 1.3 |
| 2 Ledger | D5 and D6. Absorbs schedule-the-debt. | Private loaders: 10 to 0. Lowerers: 6 to 1. Allowance formats: 10+ to 2 (ledger and tool-owned). | Side by side with wave 1, one lane per format family |
| 3 Native | The 28 OpenSpec checks, `ops/lib/checks.ex`, source rules, and the text check with a per-file baseline, run as native checks | Finding shapes: 8 to 1. Legacy-wrapped steps: tool steps only. | One lane per group |
| 4 Packs | D8, option schemas, RESHER seams and canary parity. Absorbs product text and source rules. | Product wrapper modules duplicating the platform: counted in RESHER's change | 4.1, then 4.2 and 4.3 |
| 5 Adapters | Boundary, Credo, ast-grep (nursery) | External tool steps that print text: 0 | 5.1 to 5.3 side by side |

Rollback: each wave is one landing, and reverting it restores the
previous wave. The legacy adapter stays until wave 3 is done, so every
step can always fall back to its wrapped form.
