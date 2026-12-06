## Context

See proposal.md - Why. The evidence of 2026-11-19 on the Axonn host
(`max@130.17.18.224`): gateway `memory_reserved_mb` 9216 of
`memory_total_mb` 4600 after the release, 33 starts in `AwaitCapacity`,
`lagrange-status` all ok. After the refit SQL the gateway read 4060/4600
with 13 placements. The status reader today checks only the gateway
unit (`deployment/FR-219`) and the last probe (`sandbox-launch`).

## Goals / Non-Goals

**Goals:** each of the four failures fails or warns at the first command
that could see it: the status reader, the capacity wait, the pin bump and
the pass lookup.

**Non-Goals:** see proposal.md. No new alerting channel: the existing
`product-alert` reads `lagrange-status` items, so a failing capacity item
alerts with no change there.

## Decisions

1. **Capacity is read from the release, not from SQL in the reader.**
   `product-sandbox-launch capacity` calls the release's `rpc` into a
   `Lagrange.Hosting.Beam.Placements` reading (gateways with total,
   reserved and status; waiting starts with their age). Alternative: the
   reader runs `psql`; rejected because the reader holds no secret
   (its header says so) and the schema stays the package's.
   Enforcement: `deployment/FR-429` scenarios run the reader against a
   fixture tool, as `gateway_status_test.exs` does.
2. **One amount for wait and place.** `Placements.room_for?/1` takes the
   `SandboxRecord` and computes `reservation_mb/2`, the function the
   placement uses (built in `5b8ad9c48`). Enforcement: `refit_test.exs`
   tags its test `sandbox/FR-320/S1`.
3. **Pin check is a gate step plus a warning, not a refusal in
   `lagrange.upgrade`.** A bump to a branch is a normal way to try a fix
   (the product rule: tolerate and log), but a product `main` that ships
   an unmerged framework commit is the harm. So the bump warns and the
   product's `prepush` fails. The step reads the pin from `mix.lock`,
   runs `git merge-base --is-ancestor <ref> origin/main` in
   `deps/lagrange` after `git fetch origin main`, and on a miss lists
   `git branch -r --contains <ref>`. Alternative: check at
   `mix deps.get`; rejected, it runs in every lane.
4. **Passes are looked up across `git worktree list`, not moved to the
   common dir.** `Gatehouse.Gates.ledger/2` stays per checkout (the
   import of `testing/FR-1111` writes it); `mix gatehouse.passed` reads
   the sibling worktrees' ledgers after its own. The tree comparison of
   FR-1111 is reused, so a sibling row of another tree never counts.
   Alternative: one ledger under `git rev-parse --git-common-dir`;
   rejected, concurrent gates in lanes would write one file.

5. **The preflight repairs local inputs instead of only naming them.**
   Built assets and `node_modules` are derived from tracked files and
   cost seconds to make, so a gap there is repaired, not reported
   (the product rule: tolerate and fix). A gap the preflight cannot
   repair by itself (database, disk, toolchain pins) stays a report.
   Staleness is by mtime of `priv/static/assets` against `assets/`;
   a content hash was rejected as slower with no observed miss.
   Enforcement: `testing/FR-1412` scenarios in
   `test/gatehouse/gate_preflight_test.exs`.

### Reuse record

- `Gatehouse.PassImport` (`packages/gatehouse/lib/gatehouse/pass_import.ex`):
  its tree-equality check is reused for sibling rows; its ssh read is not
  needed.
- `Gatehouse.Preflight` npm check (`packages/gatehouse/lib/gatehouse/preflight.ex:84`): reused for the
  `node_modules` detection; the repair runs its printed fix command.
- `Gatehouse.Gates.ledger/2`: reused as the per-worktree path.
- `LagrangeHost.Report` and the `gateway()` item of `lagrange-status`:
  the capacity item follows the same `(state, name, detail)` shape.
- `Lagrange.Hosting.Beam.Placements.waiting?/1` and
  `reservation_mb/2`: reused for the capacity reading.
- `mix lagrange.upgrade` (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`):
  extended with the warning, no new task.
- The `canary` step (`Ops.Canary`): checked; it guards the framework's
  push against products, the reverse direction, so not adopted.

## Risks / Trade-offs

- [The pin step needs the network to fetch `origin/main`] → it reads the
  existing `refs/remotes/origin/main` when the fetch fails and says so.
- [A sibling worktree's ledger is stale or deleted] → only a row whose
  tree equals the local tree counts, so a stale row cannot pass a
  different tree.
- [The capacity rpc adds a release call to every status run] → one
  query over gateways and one over waiting jobs, both bounded by the
  gateway count and the jobs in one queue.

## Forward review

### Related changes

- `close-the-push-guard-and-worktree-gaps`: guards the framework's push
  against products; this change guards a product's push against the
  framework. Independent.
- `hand-running-sandboxes-to-a-new-gateway`,
  `keep-the-gateway-and-product-compatible`,
  `lagrange-hosting-owns-its-gateway`: change how a deploy switches the
  gateway; none reads reservations. The capacity item is the check they
  would need after a switch.

### Options

Two-way door: a status item, a gate step and a lookup order; each is
dropped by removing it, and no stored data changes.

### Load and time budget

Status: one rpc of two indexed reads, under 1 s next to the release's
existing `rpc` calls. Pin step: one `git fetch` of one ref and one
`merge-base`, about 2 s on the network. Pass lookup: reads one small TSV
per worktree, under 50 ms for today's ~20 worktrees.

### Complexity

Status O(gateways + waiting starts); pass lookup O(worktrees × rows);
asset staleness O(files under `assets/`, excluding `node_modules`).

### Resource bounds

No process outlives a command. The rpc runs in the release node and
returns.

### Recursion and re-entry

None: no step calls itself, and the pass lookup does not follow a
sibling's siblings.
