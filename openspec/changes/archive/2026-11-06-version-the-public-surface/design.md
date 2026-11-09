## Context

`Gatehouse.Api.problems` demands a `### Breaking` entry per dropped row. `events/0` is gate-checked (`testing/FR-026`) yet absent from the snapshot. `testing/FR-300` fails a deprecation 30 days past its date. No minimum window exists. Depends on `state-the-public-surface`, because a window on 1,000 accidental rows would freeze what should go.

## Goals / Non-Goals

**Goals:** a product owner knows the cost of a pin before paying it.

**Non-Goals:** a stability guarantee beyond this.

## Decisions

### D1. New row kinds, same file

`event [:lagrange, :engine, :run, :stop]` and `task lagrange.doctor` are read from `events/0` and from a `@shortdoc` plus a tag. Rejected: a second file, which would need its own breaking check.

### D2. Dry-run compares snapshots

The task reads the target's snapshots by `git show <ref>:<path>` from the framework checkout, diffs them against the current ones, and searches the product with the reference graph. An upgrader declares the rows it covers, as `covers: [...]`. Rejected: running the upgrader on a copy, which is slower and reports nothing about unknown rows.

### D3. The window takes the deprecation date

The window rule reads `@deprecated` with its date from `testing/FR-300`. A row is removable when a landed upgrader `covers` it, or when it has been deprecated for 30 days and its `Removed after` date, if it names one, has passed: the window opens at the later of the two (SCR-001, owner, 2026-11-06).

### D4. Enforcement

| Rule | Mechanism |
|---|---|
| Events and tasks tracked | Snapshot rows, `FR-099` |
| Window | Check in `Gatehouse.Api`, `FR-101` |
| Wildcard set | Check in `Gatehouse.PackageSurface.Api`, `FR-156` |
| Impact shown | `FR-100`, with `covers:` read from upgraders |

### D5. The wildcard holds a fixed set

`flip?/3` (`packages/gatehouse/lib/gatehouse/package_surface/api.ex:139-144`)
accepts any dropped row while the CHANGELOG text holds `<package>/*` and
the date is before 2026-12-05, so a later drop in the same Unreleased
version passes unnamed. The check finds the commit that added the entry
(`git log -S` on the CHANGELOG), and allows the rows in its parent's
snapshot that its own snapshot lacks. Rejected: ending the window early,
which leaves products the same blind spot until then.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Api`, `api.snapshot` | Extended. |
| `testing/FR-300` | Adopted for dates. |
| `Gatehouse.Graph.References` | Adopted to find names in a product. |
| `testing/FR-026` `events/0` | Adopted as the source. |
| `Oban.Telemetry`'s documented events | Adopted as a model. |

## Risks / Trade-offs

- [The reference graph misses dynamic calls] → Dry-run says it covers static references only.
- [A window slows framework cleanup] → An upgrader is the fast path, and it is better for products anyway.

## Migration Plan

Snapshots gain rows in one commit. The window applies from landing onward. Rollback is a revert.

## Open Questions

None that change what gets built.

## Implementation notes

- D5: the adding commit is the newest commit `git log -S` lists for the
  `<package>/*` text on the package's `CHANGELOG.md` whose changelog still
  holds the text. While the entry is not committed yet, the commit being
  made is the adding commit, so every row it drops passes. A row the
  parent's snapshot held and the adding commit's snapshot lacks is covered;
  no other row is.
- `covers:` (D2) is a third element of an upgrade step,
  `{commit, step, covers: ["fun M.f/2", ...]}`, which
  `Lagrange.Product.Upgrade.run/5` ignores. The gate reads it from source:
  every `covers:` list of string literals in a `lib/mix/tasks/*.upgrade.ex`
  of any package beside the checked one. Literals only, so the gate needs
  no compile; a computed list is not read.
- The window (D3) reads the deprecation's age from git and its
  `Removed after` date from the source: a row may go when the package
  source at the last commit at least 30 days before today deprecates it
  (`@deprecated`, `@doc deprecated:` or `@moduledoc deprecated:`) and the
  later of the `Removed after` dates named there and at `HEAD` has passed.
  Reading `HEAD` too keeps a date moved later after the deprecation
  landed, the date its callers were last promised. `callback`, `dsl`, `event`
  and `task` rows have no deprecation attribute, so only an upgrader opens
  their window.
- The window and the `### Breaking` entry are separate findings: a dropped
  row needs both. A row a `<package>/*` flip entry covers (D5) or that
  moved to another package needs neither.
- Event rows (D1) come from `def events` (no arguments) of a public or
  extension module, read from source by a small interpreter that knows
  atoms, lists, `++`, module attributes, `var = ...`, `for` over lists and
  `Enum.map`/`flat_map` with `fn` or `&`. A body that uses anything else
  (the observability catalog's `entries()`) yields no row. The gate never
  runs package code: `Code.eval_quoted` would be a data read
  `package_surface` refuses. 47 events across engine, hosting, kernel and web kit
  hold rows now.
- Task rows (D1): the tag is the module tier. A `Mix.Tasks.*` module with
  `@shortdoc` and `tier: :public` or `:extension` gets `task <name>`. Ten
  tasks a product runs are tagged: `lagrange.upgrade`, `lagrange.doctor`,
  `lagrange.migrate`, `lagrange.rls`, `lagrange.host.playbook`,
  `lagrange.gen.extension`, `lagrange.maintain`,
  `lagrange.billing.seed_plans`, `lagrange_ai.install.chat` and
  `lagrange_ai.install.assistant`. `lagrange_host`'s `host.*` tasks are
  left to `declare-the-public-surface-in-one-place` (FR-146), which tags
  that package's entry points; tagging them then adds their task rows.
- Event and task rows have no deprecation attribute, so under FR-101 only
  an upgrader's `covers:` opens their window.
- The dry run's impact (FR-100) is `LagrangeGen.UpgradeImpact`: rows the
  packages' snapshots drop between the ref the product was last upgraded
  from and the target, kept when a product file (`mix.exs` and
  `lib`, `test`, `config`, `priv` under the root and each umbrella app)
  names them by text. A module by its full name, a function by
  `Module.name`, a callback by its module and a `def` of its name, an event
  by its list, a task by its name, a DSL row by its extension and its last
  word. No compile: an alias hides a name, which the gate's own `### Breaking`
  entry still tells the owner about. `covers:` is read from every package's
  upgrader at the target ref. The step is left out when nothing is listed,
  so a bump with no impact prints as before.
