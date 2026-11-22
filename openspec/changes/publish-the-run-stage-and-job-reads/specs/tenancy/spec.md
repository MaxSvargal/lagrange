## ADDED Requirements

### Requirement: `tenancy/FR-041` — a product lists and cancels its tenant jobs inside its tenant

`Lagrange.Tenancy.Jobs.list/4` and `cancel/3` SHALL cover the jobs of one `TenantWorker`, under its current name or a former one that an installed extension's `renamed_workers/0` maps to it. They SHALL return only jobs whose `args.tenant_id` is the scope's tenant and whose args hold every key of `match` with an equal value. A `nil` value in `match` SHALL select a job whose args lack that key or hold `null` for it. `list/4` SHALL return the live states unless given `states:`. `cancel/3` SHALL cancel only unfinished jobs and return `{:ok, count}`. A worker that is not a `TenantWorker` SHALL raise `ArgumentError`.

#### Scenario: another tenant's job is neither listed nor cancelled {#tenancy/FR-041/S1}
- **GIVEN** two available jobs of one `TenantWorker` with `thread_id: "t1"`, one for tenant A and one for tenant B
- **WHEN** `Jobs.list(worker, %{"thread_id" => "t1"}, scope_a)` and then `Jobs.cancel(worker, %{"thread_id" => "t1"}, scope_a)` run
- **THEN** the list holds only tenant A's job, the cancel returns `{:ok, 1}`, and tenant B's job is still available

#### Scenario: a job under a former name {#tenancy/FR-041/S2}
- **GIVEN** an extension whose `renamed_workers/0` maps `"Old.Worker"` to the worker, and an available job of tenant A named `"Old.Worker"`
- **WHEN** `Jobs.list(worker, %{}, scope_a)` runs
- **THEN** it holds that job

#### Scenario: a worker without a tenant {#tenancy/FR-041/S3}
- **GIVEN** a plain `Oban.Worker`
- **WHEN** `Jobs.list(worker, %{}, scope_a)` runs
- **THEN** it raises `ArgumentError` naming the worker and `TenantWorker`

#### Scenario: a nil match value selects jobs without the key {#tenancy/FR-041/S4}
- **GIVEN** two available jobs of tenant A for one `TenantWorker` with `page_id: "p1"`, one with `pass: "adapt"` and one without `pass`
- **WHEN** `Jobs.cancel(worker, %{"page_id" => "p1", "pass" => nil}, scope_a)` runs
- **THEN** it returns `{:ok, 1}` and the job with `pass: "adapt"` is still available
