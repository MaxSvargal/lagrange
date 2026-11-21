## Context

The pins and sources read for this change are Lagrange main `8170318af` and Axonn `3c750c545`. Reelsberry `9cc7d9279` names neither `StageWorker` nor `oban_jobs`.

`run-a-flow-through-one-deep-interface` is approved, and its tasks 1.1 to 1.4 are done. Task 1.4 gives `Workers.StageWorker` a public replacement for enqueueing, behind `Flow` and `Port.AgentRuns`. It names no read of a run's queued stages and no product job query. Its D2 splits the engine domain into `Threads`, `Runs`, `Decisions` and `Tuning`, which is where the run reads belong.

## Goals / Non-Goals

**Goals:**

- A product shows a run's stages, waiting ones included, without naming an internal module.
- A product reads and cancels its own tenant jobs without raw Ecto, inside its tenant.

**Non-Goals:** see proposal.

## Decisions

### D1. `Runs.stages/2` merges queued jobs with begun rows

`stages(run_id, scope: scope)`:

1. reads the run through the scope, and returns `{:error, :not_found}` for another tenant's run;
2. reads its `Stage` rows through `:for_run`;
3. reads the run's `StageWorker` jobs in `available`, `scheduled` or `retryable` state whose `(role, pass, attempt)` has no row yet.

Each result is a `%Lagrange.Engine.StageView{}` with:

- `role`, `pass` and `attempt`;
- `state`: `:queued` for a job, `:running` for a row without `finished_at`, `:finished` otherwise;
- `outcome`;
- `inserted_at`, `started_at` and `finished_at`.

The view is a struct, not the `Stage` resource, so a queued stage and a begun one have one shape.

- **Rejected: begin the `Stage` row at enqueue.** A row per queued stage changes `one_attempt_per_role` and the resume key (the `Stage` moduledoc), which is a far larger change than a read.
- **Rejected: a filter by `input` keys, such as `capture_id`.** The product holds the run id: Axonn's capture has `run_id`. A filter by input would publish the job's args as the API.

### D2. `cancel_queued_stages/2` over `Teardown.release_jobs/3`

The function checks the run through the scope, then calls `release_jobs(run_id, ["available", "scheduled"], only: [StageWorker])`, and returns `{:ok, count}`. `release_jobs/3` gains `only:` beside `except:`, and its rescue for a context without Oban stays. A `:running` stage is left alone: its worker reads the run's state on its next step, as `release_jobs/3`'s comment states.

### D3. `Lagrange.Tenancy.Jobs` for tenant workers

- `list(worker, match, scope, opts \\ [])` returns `%{id, state, args, inserted_at, attempted_at, finished_at}` for the jobs that:
  - are named by `worker` or a former name;
  - have `args.tenant_id` equal to the scope's tenant;
  - have every key of `match` equal in `args`, where a `nil` value matches a missing key or a `null` (Axonn's `:fixing` pass is the `AdaptWorker` job without `pass`);
  - are in a live state, or in `opts[:states]`.
- `cancel(worker, match, scope)` cancels the same set, unfinished states only, and returns `{:ok, count}`.
- A `worker` that is not a `TenantWorker` raises `ArgumentError`. Its jobs carry no tenant, so no filter could be made.
- Former names are the keys of every installed extension's `renamed_workers/0` that map to `worker`, which `Lagrange.Platform.Release` already reads (`platform/FR-230`).
- **Rejected: filtering by the scope inside each product query.** That is today's state, and none of the four queries does it.
- **Rejected: an Ash resource over `oban_jobs`.** It would make Oban's columns a public schema; see Non-Goals.

### D4. Enforcement

- Each scenario is in `proposed/contract.yaml`.
- The tenant scenarios are isolation tests: one tenant's call never reads or cancels the other's job.
- Axonn's `ops/seams.exs` entries go with the queries, so its seam ratchet catches a reintroduced query.

### D5. Axonn's capture workers become tenant workers (decided 2026-11-21)

Decided 2026-11-21 by the orchestrator under the operator's standing best-practice instruction: option (a). A capture belongs to a tenant, so its four workers (`CaptureWorker`, `AnalyseWorker`, `AdaptWorker`, `CompareWorker`) take `use Lagrange.Tenancy.Workers.TenantWorker` and carry `tenant_id` in their args. `Capture.Stages.cancel_page/2` then calls `Jobs.cancel/3` inside the capture's tenant, and its `raw_ecto` seam goes with the other three. Jobs queued before the deploy carry no `tenant_id`, and a `TenantWorker` fails such a job without running it, so the adoption writes the capture's tenant into the args of every unfinished capture job in the same deploy. Rejected: (b) keep `cancel_page/2` as a recorded seam, which keeps an untenanted cancel over another tenant's pages; (c) remove the no-run capture path now, which is a product change outside this one.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Lagrange.Engine.Stage` `:for_run` read | Reused for begun stages |
| `Lagrange.Engine.Teardown.release_jobs/3` | Reused, with `only:` |
| `Lagrange.Extension.renamed_workers/0` and `Lagrange.Platform.Release` | Reused for former names |
| `Lagrange.Tenancy.Workers.TenantWorker` | Reused as the gate: only its jobs carry a tenant |
| `Lagrange.Engine.Port.AgentRuns` | Not extended. A process run and a chat run both have stages, so the read sits on `Runs` |

## Risks / Trade-offs

- [A job inserted between the two reads of D1 shows twice, or not at all] → Both reads run in one transaction at repeatable read, and the job is dropped when a row with its key exists.
- [`args.tenant_id` is written as an atom key by one caller and a string by another] → Oban stores args as JSON, so the key is always a string in the row.
- [A capture job queued before Axonn's deploy has no `tenant_id`, so the `TenantWorker` would fail it unrun] → Task 4.1's migration writes the capture's tenant into every unfinished capture job's args before the new workers start (D5).
- [A product relies on cancelling another tenant's job, such as an operator cleanup] → It keeps a `raw_ecto` seam with that reason. `Jobs` never takes a system scope.

## Migration Plan

1. Land the engine reads and `Lagrange.Tenancy.Jobs`.
2. Axonn swaps each query, deletes its seam entry, moves the held-brief worker's former name into its extension's `renamed_workers/0`, and makes its four capture workers tenant workers with the args backfill (D5).
3. Rollback: the queries come back from git with their seam entries.

## Open Questions

None.
