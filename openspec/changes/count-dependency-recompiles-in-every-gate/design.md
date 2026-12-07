## Context

`mix precommit` runs in one VM. Mix loads and, when a manifest is older than a dependency's `mix.exs`, compiles the
dependencies before the alias reaches `Gatehouse.Gates.main/3` (`packages/gatehouse/lib/gatehouse/gates.ex:1056`), so
the gate never sees that time.

## Decisions

- **D1. Measure after the fact, in the gate's own VM.** The VM's start in OS time is `System.os_time/1` less the
  monotonic time since `:erlang.system_info(:start_time)`. An app was compiled by this VM when its
  `.mix/compile.elixir` (or `compile.erlang` for an Erlang app) has an mtime at or after that start. No wrapper changes,
  so every gate of every product gets the row. A test sets the start through a `Gatehouse.Config` override.
- **D2. Only `deps/` apps are a finding.** A path package recompiles when its sources change, which is the diff's own
  work. An app's origin is whether `deps/APP` exists in the tree.
- **D3. Warned, not blocked.** The fault is the host's copy or cache, not the coder's diff (the product rule: record and
  repair, refuse only on harm). The row and its event carry it to the loop and the weekly report; the ceiling of 0 is
  the line's own, so a later change can make it a ratchet in `ops/ceilings` if warnings are ignored.
- **D4. The stamp decides "unchanged lock".** Written by `testing/FR-2057` with the source's `mix.lock` hash; a clone
  of another lock legitimately recompiles.

## Evidence

- The compile headers counted in `~/loops/_loop/gates/` on 217 (proposal, `## Evidence`).
- `packages/gatehouse/lib/gatehouse/gates.ex:1056`: `main/3`, where the step table starts.

## Forward review

### Related changes

- `clone-every-gate-tree-through-one-function` (draft): the stamp.
- `rebuild-a-stale-dependent-on-the-gate-host` (draft): the opposite fault.
- `share-step-results-across-a-hosts-gate-trees` (draft): the other half of a slow precommit's time.

### Options

Two-way door: one row and one event field.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Manifest mtimes against the VM start, in `Gatehouse.Gates` | one function | same | an app with no manifest is not counted | ~80 |
| Wrapper runs `mix deps.compile` first and times it | every wrapper | every new wrapper | wrappers differ by host | ~40 x 5 |
| Parse `==> APP` lines from the log | per log reader | same | log formats drift | ~60 |
| Choice: manifests in the gate | | | | |

Switch if: an app type compiles without a manifest Mix writes; then add its marker.

### Load and time budget

One `stat` per app directory, about 150 on Lagrange, at gate start.

### Complexity

O(apps).

### Resource bounds

None held; one row, one event.

### Recursion and re-entry

n/a: the row reads files only.

### Failure and degraded mode

An unreadable `_build` or stamp gives the row with 0 apps and no finding.

### Security and tenancy

Reads the checkout's own build; no tenant data.

### Public interface

A new step name `deps compile` in the table and in `gate_step` events.

### Observability

The row, its event fields `apps`, `seconds`, `names`, and the warned line.

### Second and third step

A ratchet in `ops/ceilings` if warned rows stay unread; the same row for `MIX_ENV=dev` gates.

## Open questions

- Should the finding block the gate (a ceiling step in `ops/ceilings`) rather than warn? Options: (a) warn, as written;
  (b) block on loop and check hosts only. Recommended: (a); a coder in the loop cannot fix the host's copy.
