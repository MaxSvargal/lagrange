# Design

The keeper's update sets `meta = jsonb_set(meta, '{renewed_at}', <now>)`
on the executing jobs it holds. The fair engine's `rescue_jobs/3` adds
`coalesce((meta->>'renewed_at')::timestamptz, '-infinity') < cut` to the
Lifeline's query, where `cut` is now less `rescue_after`, then calls
`Basic.rescue_jobs/3`. A job never renewed is rescued by `attempted_at`
as before.

## Evidence

- `oban_jobs` on `axonn-prod`, 2026-12-07: every `Sites.Workers.Sweep` run
  attempted after 07:32Z on `axonn_b` is `discarded` after 600 s with no
  error; before, each completed in about 4 s.
- A telemetry probe over rpc at 08:51Z: `[:oban, :job, :stop]` with
  `:success` and `complete_job` in 1 ms for job 2530686, whose struct held
  `attempted_at` 08:51:01.07 while the row held 08:51:03.58.
- `pg_stat_activity` during the next run showed
  `UPDATE oban_jobs SET attempted_at = $1 WHERE id = ANY($2) AND state = 'executing'`,
  the keeper's `touch/2`.
- `Oban.Engines.Basic` 2.24.2, `ack_query/2`, matches
  `j.attempted_at == ^job.attempted_at`.

## Forward review

### Related changes

None open on the keeper or the fair engine's rescue.

### Options

Two-way door: the change reverts with a pin bump. Overriding every ack
callback of the engine to match on `attempt` instead would copy five of
`Basic`'s callbacks; a table of renewals would add a migration for one
timestamp per running job.

### Load and time budget

The same one update a minute per node; the rescue query gains one
predicate on rows already filtered to `executing`.

### Complexity

One changed update and one wrapped callback.

### Resource bounds

One `meta` key per job running across a tick.

### Recursion and re-entry

None.

### Failure and degraded mode

A renewal that fails is logged as before; its job is rescued ten minutes
after its last renewal, or after its fetch if never renewed.

### Security and tenancy

None; the key carries a timestamp.

### Public interface

None.

### Observability

`meta.renewed_at` shows when a running job was last renewed.

### Second and third step

None planned.
