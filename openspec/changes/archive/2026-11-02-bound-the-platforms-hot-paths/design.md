## Context

See `proposal.md`. Read in the code on 2026-11-01, at `main` 52c82093:

- `Assets.preflight/3` logs a warning and returns `:ok` when materialization fails,
  so a refused asset means a run without its assets.
- `Materialization.write_each/3` calls `Objects.get/2`, and `Objects.stream_to/3`
  exists.
- `anthropic.ex` sends `retry: false` and nothing in `model_access` says
  `cache_control`.
- `Tools.call_platform` joins content by `text` only.
- `Run.Lifecycle` and `Lagrange.Engine.Gate` declare four triggers with
  `list_tenants(Lagrange.Engine.Tenants.ListActive)`, and `run_reconcile_worker`
  calls `Tenants.active?/1` per live tenant.
- `Consumption` calls `Metering.enqueue_unit/1` once per unit.

`:api` items apply only where a profile selects that driver. CLI remains the default.

## Goals / Non-Goals

**Goals:** see `proposal.md`.

**Non-Goals:** a framework for query budgets. FR-546 is one test.

## Decisions

**D1. Stream and skip by size and key, no new index.** A file is present when its size
matches the asset's row. Alternative: a digest check, which reads the file each stage.

**D2. A breakpoint on the system prompt and the last message.** Two of the provider's
allowed four, and cheap to reason about. Alternative: the provider's automatic
caching, where it exists, varies by provider and is not visible in a test.

**D3. Retry only before the first event, three times, honouring `retry-after`.** A
retried stream could double a model's tool calls. The receive timeout rises to 120 s,
because a long prompt's first byte can take that long.

**D4. A tool result's content blocks pass through.** The text-only join stays for the
CLI result shape.

**D5. Sweeps list the tenants holding work, from one global read.** Each trigger
declares its own `list_tenants`: `Lagrange.Engine.Tenants.WithWork`, which reads the
trigger's own action once with no tenant, keeps the distinct `tenant_id`s the active set
holds, and hands them to the scheduler. The scheduler then runs its per-tenant pass only
for those tenants, so the job's tenant, `OnlyThePassTenant` and `OnlyWhileActive` work as
before. The reconcile worker reads active tenants once and compares.

*Corrected from the first draft*, which adopted `use_tenant_from_record?`. `Run` has no Ash
multitenancy, so that option gives a job with no tenant: `OnlyWhileActive` stands down
(`tenancy/FR-018`) and the run is not handled under its own tenant, which `FR-546/S1`
asks for. Making `Run` multitenant rekeys all its indexes for one sweep. The uniq is taken
in Elixir, not with `DISTINCT ON`: `:stranded`'s `NoSandboxHeld` rejects rows after the
query, so a distinct row holding a sandbox would hide its tenant's other stranded runs.

Indexes: `engine_gates_open_expiry` loses its `tenant_id` prefix (`all_tenants?: true`).
`Run` needs no new one, since it has no prefix to lose, and the partial indexes already
bound each read. `EXPLAIN` of the global reads with `enable_seqscan = off`, on the
test database's empty tables: `:lapsed_stages` on `engine_runs_stage_lease`, `:stranded`
on `engine_runs_stranded_sweep`, `:expired_and_open` on `engine_gates_open_expiry` with
`expires_at` as the index condition, `:abandoned` from `engine_threads`' primary key to
`engine_runs_thread_id_id_index`. Plans at production's row counts are unmeasured.

Queries in one pass of the four schedulers and the reconcile worker, measured by
`engine/FR-546/S1` on 2026-11-02:

| | 1 tenant | 51 tenants |
|---|---|---|
| Before, at `e44ff055` | 20 | 470 |
| After | 17 | 17 |

**D6. `Oban.insert_all` per call.** OSS `insert_all` does not apply `unique`, and it needs
none here. The writer upserts on `(source, source_event_id)`, so a replayed job collapses.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Lagrange.Storage.Objects.stream_to/3` | Adopted for D1. |
| `Req`'s `:retry` step | Adopted for D3 with `:transient` plus 429 and 529. |
| `AshOban` `use_tenant_from_record?` | Rejected in D5. `Run` has no Ash multitenancy. |
| `AshOban` per-trigger `list_tenants` | Adopted for D5. |
| `Oban.insert_all/2` | Adopted for D6. |
| `MeteringWriter.gap/2` | Adopted for FR-039/S2. |
| `Reelsberry.Media.Workdir` | Rejected. Same streaming idea, but in a product. |

### Enforcement

Each requirement has a tagged scenario, and `mix openspec.check` holds the links.
FR-546 counts queries with a telemetry handler, so a new per-tenant query fails it.

## Risks / Trade-offs

- [A global read crosses tenants] → It is an `authorize?: false` system sweep already,
  it yields only tenant ids, and each job still runs under the record's tenant. FR-546/S1
  checks that.
- [Each pass reads the work twice] → The second read is the scheduler's, once per tenant
  with work, and is the cost of keeping its per-tenant pass. Both are sized by the backlog.
- [Cache writes cost more than plain input] → A loop of one turn pays slightly more.
  Consumption already records both token kinds, so it shows.
- [A retried 429 holds a slot] → Bounded at three tries with the provider's wait.
- [Preflight still logs and continues] → This is kept: it stays visible, and a smaller
  failure rate is this change's point.
