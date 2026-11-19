## Why

The owner said on 2026-11-16 that long dependency chains are a reason loops idle, and asked to automate everything possible. A dependency counts as met only when it is archived: the roadmap resolves a dependency to met only through the archive index (`packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex:111`), the watch starts only changes with no open dependency (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:221`), and `approve --check` reports "depends on X, which is not archived" (`packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex:110`). The watch orders the startable changes by `priority:` and then by id (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:350`), so a change that 75 others wait on is started no sooner than a change nothing waits on. Under the `unprioritized` hold a change with no `priority:` never starts (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:317`), even when a prioritized change waits on it.

MEASURED 2026-11-16 at `server/main` `5169f4fe` (design.md, Evidence): 148 of 293 open changes wait on an open dependency; the longest chain has 18 links; 16 changes have every task ticked and are not archived; 104 of 335 open edges cite no requirement id of the dependency, and 53 of those are not named in the dependent's proposal either; 5 of the 7 prioritized changes that wait sit behind a dependency with no priority. Read with the rules below, 101 changes would wait and the longest chain would have 16 links.

## What Changes

- **A dependency is met once what the dependent cites from it has landed (`verification/FR-1293`).** A dependency counts as met when it is archived, when every task of it is ticked on the base, or when every requirement id or contract module of it that the dependent names has landed: each task of the dependency that names the id is ticked, or the base defines the module. The roadmap's waves and states (`verification/FR-1011`, modified), the readiness check (`verification/FR-1178`, modified) and the watch's start rule read it. Archive order is unchanged: a change whose delta modifies a dependency's requirement is archived after it.
- **Each dependency edge is backed (`verification/FR-1294`).** An edge whose dependent names no requirement id or module of the dependency and whose proposal does not name it is a warning; `mix gatehouse.openspec.status --fix` drops it. An edge that `infer-dependencies-from-contracts` adds (`verification/FR-1022`) is backed by the module it was inferred from, so one `--fix` never undoes the other.
- **The watch works blockers first (`coding-loop/FR-492`).** Among startable changes of equal priority, the one with more open changes waiting behind it starts first. A change inherits the lowest priority of the changes waiting on it, for the order and for the `unprioritized` hold (`coding-loop/FR-233`).
- **The chains are measured and their ceilings only fall (`verification/FR-1295`, `coding-loop/FR-493`).** `mix gatehouse.openspec.roadmap --chains` prints the figures above, `--rule archived` reproduces them under today's rule, and `mix lagrange.loop metrics` opens with them. Two scalar ceilings, the waiting share and the longest chain, are only lowered by `--write`; a diff that takes a figure above its ceiling is reported, and the watch keeps one orchestrator item while the base is above one.
- **Each waiting reason names what has not landed (`coding-loop/FR-271`, modified).** A dependency with every task ticked no longer holds anything; an unmet one names the cited id and the open task that names it.

## Non-Goals

- **Archiving on landing.** `hold-work-only-for-its-own-cause-and-say-so` already makes the watch archive a landed change with no open task (`coding-loop/FR-441`), and `review-and-land-a-finished-change` has the runner archive what it lands. Under `verification/FR-1293` an unarchived finished change no longer holds a start, so the backlog of 16 stops costing waiting time; it is not specified twice.
- **Task-level readiness across changes.** Starting the tasks of a waiting change that cite nothing of its dependency is cut: design.md, D7.
- Writing `priority:` into a blocker's metadata. The priority is inherited as it is read (design.md, D5).
- Removing an edge a person stated: an edge named in the dependent's proposal stays, as `infer-dependencies-from-contracts` keeps it.
- Changing which changes a person may approve, or refusing an approval over an unbacked edge.

## Metric

- Changes waiting on a dependency: 148 of 293 on 2026-11-16 under the archive rule; 101 when read by `verification/FR-1293` and `verification/FR-1294`; target at or under 101 on the first `--chains` run after this lands, falsified by `--chains` printing more on the same tree.
- Longest chain: 18 links on 2026-11-16; 16 under the new rules; the ceiling falls with it.
- Unbacked edges not named in a proposal: 53 on 2026-11-16; target 0 after task 3.2.
- Prioritized changes waiting behind a dependency with no priority that the hold keeps from starting: 5 on 2026-11-16; target 0 (`coding-loop/FR-492/S3`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1293`, `verification/FR-1294` and `verification/FR-1295`; modifies `verification/FR-1011` and `verification/FR-1178`.
- `coding-loop`: adds `coding-loop/FR-492` and `coding-loop/FR-493`; modifies `coding-loop/FR-271`.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Roadmap` (the met rule, the waiting counts, `--chains`), `Gatehouse.OpenSpec.Ready`, `Gatehouse.OpenSpec.Status` (the backed-edge warning and its `--fix`), `mix gatehouse.openspec.approve` (prints unbacked edges), `mix gatehouse.openspec.roadmap`, the archive order of `mix gatehouse.openspec.archive_ready`.
- `packages/lagrange_loop`: `Lagrange.Loop.Watch` (`read/2`, `decide/2`, the order and the inherited priority), `Lagrange.Loop.Status` (`metrics`), the orchestrator brief.
- `ops/baselines/blocked_share.ceiling` and `ops/baselines/longest_chain.ceiling`, new scalar ceilings.
- `depends_on` lines of the open changes whose edges task 3.2 drops, in one commit.
- Products: none to change. A product's tree reads the same rules; its edges that cite nothing get the warning.
