## Evidence

`packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_sync.ex` writes the
region between `<!-- ash-derived:start` and `<!-- ash-derived:end -->`; the
repository's `.gatehouse.exs` holds `openspec/specs/**` in `readonly:`, so
`Gatehouse.Readonly` refused any agent edit of a `contract.md`, the
regenerated region included. REPORTED 2026-12-18 by the orchestrator: RESHER
changes 81, 92, 175, 19, 21, 28 and 50 wait on the person step "Ash sections
diverge from the resources".

## Decisions

- The readonly pass uses the existing `readonly_written/3` seam beside
  `ArchiveMove` and `ApproveReplay`. It compares the file with its first
  region blanked against the base, then recomputes the region from the
  tree's domains; the marker alone proves nothing.
- The landing step lives beside the `regenerate` merge driver in
  `Gatehouse.MergeDrivers`, which every landing route already reaches. It
  runs only when a tracked Markdown file holds the marker, so a project
  without generated regions spends one `git grep`.
- `ash_sync --check` regenerates first only off the base, so the check
  host's run on `main` stays a strict check.

## Forward review

### Related changes

`verify-and-sync-a-products-richer-ash-contract` widens what the sync
renders; this change only decides who may write the region and when.
`land-only-a-statically-green-main` added the static step the landing
regeneration runs before.

### Options

Two-way door: the pass is one extra answer to `readonly_written/3` and the
landing step one clause per route, each removed by a revert. Dropping
`contract.md` from `readonly:` was rejected because it would leave the
hand-written text unprotected.

### Load and time budget

The readonly pass reads only the held `contract.md` files whose frame is
unchanged, and loads the domains once. The landing step adds one `git grep`
and, when a region exists, one `mix gatehouse.openspec.ash_sync` run.

### Complexity

One public function in `Gatehouse.OpenSpec.AshSync`, one in
`Gatehouse.MergeDrivers`, one clause in each landing route.

### Resource bounds

Each run reads the changed files only. The sync renders one region per
domain.

### Recursion and re-entry

A second regeneration on a current tree finds nothing to commit and makes no
commit.

### Failure and degraded mode

A sync that fails refuses the landing with its output. A region the readonly
pass cannot judge, for example because the domains do not load, stays a
finding.

### Security and tenancy

The pass passes only what the sync itself renders from the tree's code, so an
agent cannot write chosen text into a read-only file through it.

### Public interface

`Gatehouse.OpenSpec.AshSync.written/3`, `Gatehouse.MergeDrivers.ash_sections/2`,
exit 17 and step `ash_sections` of `mix gatehouse.hotfix.land`, the commit
subject `specs: regenerate Ash sections`.

### Observability

The derived commit names itself by its subject. The hotfix landing prints
`ash_sections:`, and the loop lander reports a failed regeneration as gate
finding `ash_sections`.

### Second and third step

When a product needs it, the same pass can cover other derived regions
(`dsl`, `gates`) once their writers can recompute them.
