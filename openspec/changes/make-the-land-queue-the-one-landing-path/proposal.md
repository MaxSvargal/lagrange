## Why

The owner, 2026-11-30 (translated): "What are waves? Can we stop multiplying entities and standardize and unify everything inside the autonomous loops? Can hotfixes be standardized at the loop level? The trains themselves? What else? What is the state of our architecture and system design?" Then, on the model below: "I agree with the proposals; work the architecture out deeply in advance and implement it."

Landing a branch on `main` runs through three implementations that each grew their own words:

- The platform queue (`Gatehouse.OpenSpec.Land`, its `Train`, `Split`, `Steps`, `Seed` and `Lock`, about 1900 lines, and `Lagrange.Loop.Land`, 346 lines, `packages/lagrange_loop/lib/lagrange/loop/land.ex:1`). It is built and tested, and only tests call its train functions today: no module outside `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex:1` calls `Land.Train.drain/3`, `form/3` or `due?/3`.
- The orchestrator's bridge, `~/orch/trainq.sh` on dev2 (2301 lines; the tracked copy `lagrange-trainq` has 2177 and has drifted from it), with about 60 event kinds: hotfix, train, express, half flight, pipe, cheap check, rehearsal set, culprit search, red class, NORECHECK, fix-forward items. Every landing since 2026-11-24 went through it.
- The seat entry of the check host, `lagrange-lane-gate` (1562 lines of bash), beside the Elixir seat queue `Gatehouse.HeavyRun.Queue` (1366 lines).

Each incident added a change: 232 open changes concern landing, checks, queues and seats (202 approved, 23 drafts, 7 in progress). The four that already describe the one queue (`land-every-lane-through-one-queue`, `keep-one-train-in-flight`, `carry-the-train-bridges-verbs-into-the-land-queue`, `land-a-hotfix-through-the-land-queue-and-retire-the-train-bridge`) hold 46 open tasks and no order between them, while new drafts (`fold-a-long-landing-queue-into-one-merge-wave`, `gate-a-hotfix-on-its-precommit-and-alert-a-red-main`) add a fourth and fifth kind of unit to the bridge.

The bridge's own log, 2026-11-24 to 2026-11-30: 85 trains landed; 170 trains went red, 101 of them classed as the tree's own, and 86 entries were held; 92 hotfixes ran, 43 ended green; 155 queue entries were moved, edited or held by hand. On 2026-11-30 three lanes were held for steps that were red on `main` itself, because a train red on a step its base also fails reruns once and then holds every entry (`coding-loop/FR-850/S7`).

## What Changes

One model, built into the platform queue that exists, so that the bridge has nothing left to do:

- **`coding-loop/FR-1966`: one entry kind with a priority.** An entry is a branch with its options and a priority, `normal` or `urgent`. `mix gatehouse.land enqueue BRANCH --urgent --grant ID --reason TEXT` queues an urgent entry; urgent entries form batches of urgent entries only, ahead of every normal entry. The `hotfix` verb of `coding-loop/FR-1621` becomes this enqueue; the train's `express` (`coding-loop/FR-851`) and the bridge's `--priority loop` are the same priority.
- **`coding-loop/FR-1967`: one check policy for every batch.** `land: [check:, prove:]` in `.gatehouse.exs` names the check a batch passes before it lands (`:affected`, the affected selection of the batch's merged tree, or `:full`, the prepush) and when the full prove runs (`:before` the landing, as today, or `:after` it). With `prove: :after` a batch lands once its check is green, the full prove of the new `main` is queued, a newer `main`'s prove replaces a queued older one, and the next batch forms at once. A hotfix and a train are the same batch under the same policy.
- **`coding-loop/FR-1968`: one record of `main`.** Each repository's queue keeps one record of the last full prove of `main`: its sha, green or red, the red steps and the failing tests. A batch whose check is red only on steps or tests that the record holds red lands, with `base_red` in its land-log row, and holds no entry. A red record opens one inbox item `main-red:REPO`, which the next green record closes.
- **`coding-loop/FR-1969`: a red `main` finds its batch and opens a fix-forward item, with no revert.** The batches landed since the record's last green are the suspects: one batch of one entry is the culprit at once; otherwise the failing tests run alone on each landed `main` in order and the first red one names its batch, then `Split` names its entry. The culprit's change gets one item `fixforward:REPO:BRANCH` with the steps, the tests and the log. Landing goes on.
- **`coding-loop/FR-1970`: one seat order.** The seat entry admits by a class its caller names: `main` (the prove of `main`) first, then `land` (batch checks, urgent first), then every other run. A class is an argument, never read from a ref name.
- **`coding-loop/FR-1971`: the bridge only shrinks.** The line count of the bridge script is a ceiling in `ops/baselines/bridge_lines.ceiling`; a commit that grows it is red, and each port of a bridge behaviour into the queue lowers the ceiling in the same commit. A behaviour of landing is added to the platform queue, never to the bridge.

A merge conflict between an entry and the base stays the work of `coding-loop/FR-1623` (the lander merges `main` into the entry when the merge drivers resolve it) and `coding-loop/FR-1888` (a held entry launches its own lane): no wave and no merge session of the lander.

The order in which the open landing changes are built, and what becomes of each of the 232, is design.md's "Build order" and `register.tsv` in this change.

## Non-Goals

- Moving `lagrange-lane-gate` into Elixir. Its seat claims stay as they are; this change gives them one order (`coding-loop/FR-1970`). Folding the bash seat entry into `Gatehouse.HeavyRun.Queue` is a later change, once the bridge is gone.
- Withdrawing approved changes. The register names the approved changes this one makes unnecessary; the person withdraws each through the change-request path after approving this one.
- Changing what a check runs. `step:affected`, the prepush and the rehearsal stay as they are; this change decides which one gates a batch and when.
- Reverting a red `main`. The owner's affected-only grant (2026-11-27) is fix forward, no revert.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: six requirements, `coding-loop/FR-1966` to `coding-loop/FR-1971`.

## Evidence

- `~/orch/trainq/events.log` on dev2, 2026-11-24T15:33Z to 2026-11-30T06:00Z: 85 `LANDED`, 170 `RED` (101 `class=real`), 86 `HELD-RED`, 92 `HOTFIX`, 43 `HOTFIX-GREEN`, 155 `REQUEUED-HAND`, `EDITED-HAND`, `SUPERSEDED-HAND` and `HELD-HAND` rows.
- 2026-11-30T05:59Z: `ALERT MAIN-RED lagrange step:package_surface` named the base as red too, while `lgfollow-1129b` and `lgtails-1129b` were each judged on it.
- `grep -rln 'Land.Train' packages/*/lib` on 2026-11-30 names only `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex:1` itself.
