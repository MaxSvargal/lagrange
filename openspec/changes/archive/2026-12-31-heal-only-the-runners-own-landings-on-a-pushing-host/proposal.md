## Why

`heal-a-diverged-loop-base` (`coding-loop/FR-881` to `FR-883`, built by lane `lgready-1128` and on main at e54eca443) lets the watch rebuild a diverged loop base when every local-only commit is the runner's. Its lane report (`~/lanes/lgready-1128.md`, "Risks as draft texts" D1 and D2) names two gaps in that rule. Both are about which divergence the heal may rebuild, so they share one change.

- **D1, heal churn on a host that does not push.** The watch lands on `main` and pushes only when `config[:push]` is true (`lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/watch.ex:93`). The loop host's settings carry no `push:` (`coding-loop/FR-892` of the approved `push-the-lagrange-loops-landings-to-its-mirror` sets it, unbuilt: 0 of 3 tasks). So a land branch that the heal queues lands only on the local main; when the mirror moves again the base diverges again and the heal runs again. Each cycle leaves a `refs/loop/diverged/*` ref (`lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/watch.ex:1603`) and a queue entry.
- **D2, runner identity by e-mail.** A local-only commit counts as the runner's when its author e-mail is the checkout's `user.email`, it has a `Change:` trailer or is a merge, and no `Approved-By:` other than `runner` (`lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/watch.ex:1593`). A person who commits on the loop host as the same git user with a `Change:` trailer is healed as the runner. The runner's commits are made with `Git.runner_env/0` (`lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/git.ex:36`, `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/worktree.ex:263`), which no trailer records.

Open drafts and approved changes checked first: `push-the-lagrange-loops-landings-to-its-mirror` (approved, `coding-loop/FR-892`, `FR-893`) makes the host push; it does not say what the heal does until then, and an approved change is not edited here. `heal-a-diverged-loop-base` (approved, built) is the source. `merge-the-base-in-the-runner-by-its-published-ref` (draft) merges the published ref into a run, not the base. No open draft names the heal's runner test or a run trailer.

## What Changes

- **`coding-loop/FR-1644`: a heal on a host whose landings do not push asks once instead of rebuilding.** When the loop settings do not set `push: true`, a divergence that `coding-loop/FR-881` would heal keeps the base and opens one item `heal_unpushed:BASE` for the person naming the setting `loop: [push:]` (`coding-loop/FR-892`) and the local-only commits. The item is not reopened while it is open, and closes when the base no longer diverges or `push:` is set. With `push: true` the heal is FR-881's.
- **`coding-loop/FR-1645`: the runner's commits carry `Loop-Run:` and the heal requires it.** Every commit the runner makes through `Git.runner_env/0` carries the trailer `Loop-Run: RUN_ID`. The heal counts a local-only non-merge commit as the runner's only with that trailer, besides FR-881's tests; a merge counts when each of its local-only parents' commits does.

## Non-Goals

- Building `coding-loop/FR-892` (the push itself) or changing what a heal rebuilds.
- Trusting a trailer as a security boundary: a person can still write it by hand; the trailer separates the runner from an ordinary person commit, not from a forged one.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1644` and `FR-1645`, beside `coding-loop/FR-881` and `coding-loop/FR-892`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: the watch tick on every loop host that heals a diverged base.
  Cost: on a host without `push: true` a divergence waits for a person, as before the heal, with one item instead of a cycle of rebuilds.
  Escape hatch: `heal_diverged: false` keeps the orchestrator item of today; `push: true` restores FR-881's heal.
- `packages/lagrange_loop/lib/lagrange/loop/git.ex`: every runner commit (task, archive, merge) through `Git.runner_env/0`.
  Cost: one trailer line per runner commit.
  Escape hatch: none needed; the trailer changes no tree and no gate.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Heals per divergence on a host without `push: true` | one per mirror move (D1) | 0, one open item |
| Local-only person commits healed as the runner's | possible (D2), not counted | 0 |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (heal), `packages/lagrange_loop/lib/lagrange/loop/git.ex` (runner trailer and `local_only/3` reading it), `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` and the other runner commit paths.
