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

The window rule reads `@deprecated` with its date from `testing/FR-300`. A row is removable when its date is 30 days old, or a landed upgrader `covers` it.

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
