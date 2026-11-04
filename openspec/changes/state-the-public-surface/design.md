## Context

See proposal.md, Why. `Gatehouse.Graph.References` decides the tier in a `cond` (`references.ex:226-236`): `@moduledoc false` is internal, a `tier:` tag wins, a text moduledoc is `:public`, otherwise `:undocumented`. `tier.ex` counts `:public` and `:extension` as published. An earlier draft of the connection change said an untagged module already counts as internal, and that was wrong. Full reference counts are in `refs-by-module.txt` from the audit, and task 1.1 regenerates them, because that file is not in the repository.

Measured 2026-11-05 by task 1.1, `Gatehouse.Tier.consumers/2` over Lagrange's packages, per product; the lists are in `named.tsv`:

| Product | Framework modules named | From `apps/*/lib` | Untagged | Untagged from `apps/*/lib` | Internal today |
|---|---|---|---|---|---|
| Reelsberry `d44c8ec` | 48 | 25 | 36 | 16 | - |
| Axonn `13b01a9ef` | 879 | 405 | 643 | 359 | 167 |

Reelsberry's 25 is the audit's 24 plus one named since. Axonn's 359 is the audit's 375 less what has been tagged since; its 167 is its ceiling. The whole-tree counts include tests, config, `ops/` and `.gatehouse.exs`, which `mix gatehouse.tier` also reads.

## Goals / Non-Goals

**Goals:** the snapshot, the tier check and a person all agree on what is public.

**Non-Goals:** reshaping big public roots. `Lagrange.Engine` stays, and tags decide what it promises.

## Decisions

### D1. Tag first, facade next, flip last

The order is fixed. Tag every module a product names and that should be public. Build the facade and move callers. Then flip the `cond` so a text moduledoc means internal. Flipping first would turn 375 Axonn names into debt on the same day, and many of them would be names that deserve to be public. Rejected: a codemod tagging everything `:public`, since that restates today's accident.

### What task 4.1 left

The flip is written and not committed. `References.tier` gives a text moduledoc without a tier the new tier `:untagged`, and a text moduledoc with `tier: :public` stays `:public`. A tag without text stays `:undocumented`. A distinct atom, not `:internal`, keeps `new_exports` (`!= :internal`) and `package_surface` (`== :internal`) checking those modules. `Gatehouse.Tier.references` then counts them, which gives `platform/FR-088/S1`. `Tier.surface_report/1` and `mix gatehouse.tier --surface` print the published modules by package (`S2`). Two fixtures that meant public gained `tier: :public`. With these changes the gatehouse suite passes (439 tests).

Still open:

- Rewrite every package's `api.snapshot`.
- Add the one Breaking entry with the dated exemption (D2).
- Measure `ops/lib/layers.ex`, whose `public?` reads `[:public, :extension]` and will report new private references.
- Run `mix precommit` and `mix prepush`.

### D2. The flip is one breaking event

`Gatehouse.Api.problems` demands a `### Breaking` entry per dropped row. The flip drops about 1,000 modules, so one entry with a package-level glob is accepted for this commit only, through a dated exemption in the changelog check. Rejected: one line per row, which nobody reads.

### D3. The facade

```elixir
Lagrange.Engine.Port.AgentRuns.start_run(thread, text, opts) # {:ok, %RunView{}} | {:error, %Refused{}}
Lagrange.Engine.Port.AgentRuns.signal(run, :name, payload, opts) # :ok | {:error, %Refused{}}
```

`%Refused{reason: atom, detail: term}` is a Splode error of class `:invalid`, matching Ash's errors. It lives only on the facade, so no other package changes. Task 1.2 reads whether `AgentRuns.start_run/3` and `Engine.start_run` differ in being sync or async, which is unverified. If they differ, the facade takes `async:` and the old difference becomes one option. Reads that Axonn uses from `Pipeline` and `Pipelines` get tagged where they stand.

Answer of task 1.2, read 2026-11-05:

- `Port.AgentRuns.start_run/3` (`lagrange_engine/lib/lagrange/engine/port/agent_runs.ex:225`) dispatches to `Port.Live.start_run/3` (`port/live.ex:35`), which calls `Engine.request_run` (`engine.ex:62`), the `Run.:request` create (`run/lifecycle.ex:246`) run by `Run.Request.create/3` (`run/request.ex`). It admits the run, enqueues the first stage through Oban and returns once the run is durable: **async**.
- `Engine.start_run` (`engine.ex:94`) is the `Run.:start` transition (`run/lifecycle.ex:359`), admitted to running, taken by the stage worker: **sync**, and not a way to start a run from a thread. Two Axonn modules call it after admitting a run by hand: `apps/axonn/lib/axonn/design/capture/runs.ex:51` (a house run with no tenant slot) and `apps/axonn/lib/axonn/studio/parked_run.ex:33` (a run parked at a gate). Reelsberry calls it in one test (`apps/reelsberry/test/reelsberry/deliverables_test.exs:29`).
- So the facade takes no `async:` option: it starts the way `start_run/3` does today. The two hand-rolled starts are named here and left as they are; they reach code interfaces on `Lagrange.Engine`, which stays public, and covering them is a later change.
- Refusals today: `Run.Request` wraps every reason in `Run.Request.Refused` (Splode, `reason` only), and `Port.Live` unwraps it to the bare reason (`port/live.ex:46-57`). `Engine.signal/4` (`engine.ex:362`) answers `:ok` for a run already over.
- `Port.AgentRuns` already exists, tagged `:extension`: it is the behaviour adapters implement and the dispatcher products call. The facade is that module. `start_run/3` keeps its callback; the dispatcher turns any `{:error, term}` an adapter returns into `%Refused{}`, and `signal/4` is added beside it.

What task 3.1 built, 2026-11-05:

- `Port.AgentRuns.Refused` turns any refusal shape into one: a bare atom, a `{reason, ...}` tuple, `Run.Request.Refused` and an Ash error that wraps one. Its `from/1` is `@doc false`: products match the struct, they never build one.
- `signal/4` reads the run with the caller's options, as `Engine.signal/4` does, so Axonn's `authorize?: false` call moves over unchanged. A run in a terminal state refuses with `:run_finished` and the state as `detail`. `Engine.signal/4` keeps its "`:ok` either way" contract; only the facade refuses. The check runs before the engine takes the run's lock, so a run that ends between the two still answers `:ok`: the signal is dropped, which is what the engine did before.
- `Lagrange.Engine.Test.signal/3` goes through the facade and drops a `:run_finished` refusal, so a product test that sends a late webhook keeps passing.
- `signal/4` has no product caller in the tree until Axonn's request signal moves over (task 3.2), so `surface.baseline` gets a `product` row for it, beside `start_run/3`, and `usage-rules.md` names both.

What task 3.2 built, 2026-11-05:

- The rewrite is a step of `mix lagrange_kernel.upgrade`, keyed to `2917ace1`, not a new `lagrange_engine.upgrade`: the engine reaches `Lagrange.Product.Upgrade` only in its test build, and `mix lagrange.upgrade` already runs the kernel's task. The step is `Upgrade.rename_call/3`, which rewrites `Lagrange.Engine.signal/4` calls, aliased or not, to `Lagrange.Engine.Port.AgentRuns.signal/4` and opens only the files that make one. Igniter's own `rename_function/4` does nothing once every file is included (it returns early on `included_all_elixir_files?`), and rewriting every file would reformat a product's no-parens router calls.
- The refusal shape of `start_run/3` needs no rewrite in Axonn: both callers hand the reason on to `Destination.hand_back/3`, which logs it and shows one sentence. Axonn's `AxonnWeb.Api.Refusal` implements a protocol for `Run.Request.Refused`, on the JSON:API path that never goes through the facade; it stays and counts as one internal reference.
- `Admission`, `Flow.Runner`, `Workers.StageWorker` and `Run.Request.Refused` are tagged `tier: :internal` now, as sorted in D6; `Run.Request`, `Flow.Signals` and `Port.Live` already were. `Engine.start_run` and `Engine.request_run` are code interfaces of the public `Lagrange.Engine` domain, so no module tag can hide them; Axonn's two hand-rolled starts stay as D3 records.
- Verified on a clone of Axonn `13b01a9ef` under the scratchpad, built against this branch with `LAGRANGE_PATH`. The branch's packages need `ash_sandbox` v0.2.1 and `ex_sandbox` `1bd2998`, which Axonn's lock predates; the clone took both lock lines and checkouts from this workspace, with no network. `mix compile --warnings-as-errors` passed in `dev` before the upgrade, and in `dev` and `test` after it. The upgrade changed two files: `apps/axonn/lib/axonn/design/request.ex:192` and one promoted test. Axonn's suite was not run.

### D4. The ceiling resets once

Each product's `internal-framework-references.ceiling` is rewritten to the measured count in the upgrader's commit, with its reason, and then only falls. The end date for that debt comes from `give-every-ratchet-an-owner-and-an-end`.

### D5. Enforcement

| Rule | Mechanism |
|---|---|
| Untagged is internal | The `cond` in `References`, plus `FR-088/S1` |
| Surface is listed | `--surface` reading the same tier function, so it cannot drift |
| One way to start a run | Other starters tagged internal, counted by `testing/FR-293` |

### D6. The sort of task 2.1

`sort.tsv` sorts each of the 646 modules in `named.tsv` once, by the first rule that fits:

1. **Move off**, a run starter or refusal the facade replaces (`engine/FR-547`): `Engine.Admission`, `Engine.Workers.StageWorker`, `Engine.Flow.Runner`, `Engine.Run.Request.Refused`. Axonn's hand-rolled and flow starts keep naming them, counted under its ceiling, until a later change covers them.
2. **Promote `:extension`**, a module a product builds on: it declares `@callback`, defines `__using__`, or is a Spark DSL, and product code or a product test of a test-support module names it.
3. **Promote `:public`**, an Ash domain or resource: products read them through their domain, and `ops/contexts.exs` already exports them.
4. **Promote `:public`**, named from product code: `lib`, `dev`, `config`, `priv`, `ops` or `.gatehouse.exs`.
5. **Promote `:public`**, test support a product test builds on: a module of `lagrange_test_kit` or `lagrange_test_kit_web`, or under a `Test`, `TestKit`, `Testing`, `TestSupport` or `Fake` segment, or ending in `Case`.
6. **Move off**, otherwise: a product test reaching into an internal module. It stays internal and counts under the product's ceiling.

Counts: 18 extension, 528 public, 100 move off. Rule 4 is not the rejected codemod: it promotes what a product runs on, about half of today's accidental public modules, and leaves the rest internal at the flip.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Graph.References` and `tier.ex` | Extended. |
| `api.snapshot` and `Gatehouse.PackageSurface` | Adopted for the listing. A new manifest is rejected. |
| `LagrangeTestKit.surface/0` | Adopted as the model of a stated surface. |
| `testing/FR-293` | Adopted as the ceiling. A second count is rejected. |
| `Lagrange.Product.Upgrade` `rename/2` | Adopted for call-site rewrites. |
| Ash Splode | Adopted for `%Refused{}`. |

## Risks / Trade-offs

- [A published module loses its tag by accident] → Task 2.2 diffs the surface against every name both products use, and the canary shows the rest.
- [The facade adds a layer over `AgentRuns`] → It is one module that replaces two public entries, and the old ones stop being promises.
- [The glob exemption hides a real break] → It expires by date and names this change.

## Migration Plan

1. Tag in place, with no behaviour change. 2. Land the facade and the upgrader. 3. Move both products' pins. 4. Flip the default and reset ceilings in one Lagrange commit, then in each product's upgrade.

Rollback before step 4 is a revert. After step 4, a revert restores the old default, and tags stay harmless.

## Open Questions

- Answered by task 1.2 (D3): `AgentRuns.start_run/3` is async and `Engine.start_run` is a sync state transition, not a second starter.
