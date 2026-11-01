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

**D5. Sweeps read globally and find the tenant from the record.** `ash_oban` allows
`use_tenant_from_record?` on a global read. Each needs a partial index for its filter,
which is an AshPostgres `custom_indexes` entry with `all_tenants?: true`, because the
default prefixes `tenant_id` and would not serve a global read. The reconcile worker
reads active tenants once and compares. Alternative: skip tenants with no live runs,
which still lists them.

**D6. `Oban.insert_all` per call.** OSS `insert_all` does not apply `unique`, and it needs
none here. The writer upserts on `(source, source_event_id)`, so a replayed job collapses.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Lagrange.Storage.Objects.stream_to/3` | Adopted for D1. |
| `Req`'s `:retry` step | Adopted for D3 with `:transient` plus 429 and 529. |
| `AshOban` `use_tenant_from_record?` | Adopted for D5. |
| `Oban.insert_all/2` | Adopted for D6. |
| `MeteringWriter.gap/2` | Adopted for FR-039/S2. |
| `Reelsberry.Media.Workdir` | Rejected. Same streaming idea, but in a product. |

### Enforcement

Each requirement has a tagged scenario, and `mix openspec.check` holds the links.
FR-546 counts queries with a telemetry handler, so a new per-tenant query fails it.

## Risks / Trade-offs

- [A global read crosses tenants] → It is an `authorize?: false` system sweep already,
  and each action still runs under the record's tenant. FR-546/S1 checks that.
- [Cache writes cost more than plain input] → A loop of one turn pays slightly more.
  Consumption already records both token kinds, so it shows.
- [A retried 429 holds a slot] → Bounded at three tries with the provider's wait.
- [Preflight still logs and continues] → This is kept: it stays visible, and a smaller
  failure rate is this change's point.
