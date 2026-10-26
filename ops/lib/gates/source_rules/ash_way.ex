defmodule Ops.Gates.SourceRules.AshWay do
  @moduledoc "Raw `Repo`/`Ecto` access and Ash reads filtered in memory, each only in its permitted files (`testing/FR-026`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [lib: 0]

  @raw_ecto %{
    "apps/axonn_web/lib/axonn_web/plugs/health.ex" =>
      "`SELECT 1` against the platform repo is the health answer; it reads no resource",
    "apps/axonn/lib/axonn/studio/organization.ex" =>
      "usage analytics sum consumption per day, run and model with a GROUP BY " <>
        "and filtered aggregates, which an Ash read cannot spell; the query names " <>
        "the scope's tenant itself",
    "apps/axonn/lib/axonn/hosting/workers/await_capacity.ex" =>
      "finds and wakes its own queued `Oban.Job` rows (`Oban.retry_all_jobs/1` " <>
        "takes an Ecto query); no Ash resource owns `oban_jobs`",
    "apps/axonn/lib/axonn/design/capture/runs.ex" =>
      "cancels a run's queued stage jobs with `Oban.cancel_all_jobs/1`, which " <>
        "takes an Ecto query; no Ash resource owns `oban_jobs`",
    "packages/axonn_platform/lib/axonn/platform_migrations.ex" =>
      "reads the repo's migration config and inserts split parts' versions into " <>
        "`schema_migrations`, which `Ecto.Migrator` owns and no Ash resource does",
    "packages/axonn_platform/lib/axonn/metering/actions/run_spend.ex" =>
      "one aggregate over a run's consumption records and its stages' open " <>
        "reservations; no Ash aggregate spans the two domains",
    "packages/axonn_platform/lib/axonn/metering/metering.ex" =>
      "`platform_tokens_by_tenant/1` sums a page of tenants, each over its own " <>
        "period, grouped by tenant in one statement; an Ash aggregate cannot group",
    "packages/axonn_engine/lib/axonn/engine/evals/experiments/figures.ex" =>
      "`runs/1` reads an experiment's finished runs with each one's engine-wall " <>
        "flag and summed cost, grouped by run in one statement; an Ash read " <>
        "cannot sum another domain's rows per row",
    "packages/axonn_engine/lib/axonn/engine/evals/experiments/results.ex" =>
      "each arm's duration percentiles and wall counts by code, grouped by arm " <>
        "in one statement each; an Ash aggregate cannot group",
    "packages/axonn_engine/lib/axonn/engine/validations/declared_by.ex" =>
      "reads one run's pipeline column inside a child row's validation; " <>
        "an Ash read there would run the run's policies under the child's actor",
    "packages/axonn_platform/lib/axonn/tenancy/workers/backfill_content_key.ex" =>
      "fills tenant_id on run child tables in 5,000-row UPDATE ... FROM batches; " <>
        "no Ash action expresses a set-based update across a join",
    "packages/axonn_engine/lib/axonn/engine/atlas/live.ex" =>
      "counts `Oban.Job` rows per queue and state for the live atlas; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/axonn_engine/lib/axonn/engine/performance/percentile.ex" =>
      "an `AshPostgres.CustomAggregate`, whose callback returns an `Ecto.Query.dynamic` " <>
        "by contract; the aggregate itself is declared on the resource",
    "packages/axonn_engine/lib/axonn/engine/performance.ex" =>
      "runs the performance page's grouped percentile reads with a timeout; " <>
        "no Ash aggregate groups by a column, and one aggregate per group grew " <>
        "the statement past 100 KB",
    "packages/axonn_engine/lib/axonn/engine/performance/roles.ex" =>
      "per-role percentiles in one GROUP BY over a query compiled from an Ash " <>
        "filter via `Ash.Query.data_layer_query/1`; no Ash aggregate groups by a column",
    "packages/axonn_engine/lib/axonn/engine/performance/stages.ex" =>
      "per-role (and per-digest) stage figures in one GROUP BY over queries " <>
        "compiled from Ash filters via `Ash.Query.data_layer_query/1`; no Ash " <>
        "aggregate groups by a column",
    "packages/axonn_engine/lib/axonn/engine/teardown.ex" =>
      "cancels `Oban.Job` rows by `args->>'run_id'`; no Ash resource owns `oban_jobs`",
    "packages/axonn_platform/lib/axonn/tenancy/fair_engine.ex" =>
      "an `Oban.Engine` implementation; it is Oban's own job table",
    "apps/axonn/lib/axonn/hosting/workers/request_activity_scrape_worker.ex" =>
      "reads and writes `Oban.Job.meta`, the previous pass's state",
    "packages/axonn_engine/lib/axonn/engine/workers/stage_worker.ex" =>
      "writes its wait counter into `Oban.Job.meta`",
    "apps/axonn/lib/axonn/design/stage_jobs.ex" =>
      "reads a capture's `Oban.Job` rows by `args->>'capture_id'` for stage times; " <>
        "no Ash resource owns `oban_jobs`",
    "apps/axonn/lib/axonn/design/capture/stages.ex" =>
      "cancels a page's unfinished `Oban.Job` rows by `args->>'page_id'` and " <>
        "`args->>'pass'`; no Ash resource owns `oban_jobs`",
    "apps/axonn/lib/axonn/design/workers/layout_repair_worker.ex" =>
      "`pending?/1` reads incomplete `Oban.Job` rows by `args->>'variant_id'`; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/axonn_platform/lib/axonn/tenancy/purge.ex" =>
      "counted batched DELETEs of a finalized organization's rows; each WHERE " <>
        "is compiled from an Ash filter via `Ash.Query.data_layer_query/1`, " <>
        "plus one migration ledger table no resource owns",
    "apps/axonn/lib/axonn/hosting/reencrypt_credentials.ex" =>
      "rewrites the raw ciphertext of every `AshSandbox.EncryptedSecret` column " <>
        "in one transaction per table; an Ash read decrypts under the current key " <>
        "only, and an update would run each resource's actions over a key rotation",
    "apps/axonn/lib/axonn/hosting/reap_storage.ex" =>
      "a counted DELETE of settled `OrphanedStore` rows; the resource " <>
        "deliberately declares no read that could own the filter (see its moduledoc)",
    "packages/axonn_platform/lib/axonn/tenancy/changes/hold_provision_claim.ex" =>
      "clears a claim column after the transaction without running the " <>
        "tenant's update validations; a failure is logged and swallowed",
    "apps/axonn/lib/axonn/design/skills/default.ex" =>
      "`Repo.transaction` around Ash actions; `Ash.transact/3` would wrap " <>
        "`{:skill_not_shipped, name}` in `Ash.Error.Unknown` for callers that match on it",
    "packages/axonn_engine/lib/axonn/engine/changes/name_a_settled_call.ex" =>
      "reads the `name` an earlier `:tool_call` row carried, matched on " <>
        "`payload->>'tool_use_id'`, from inside `RunEvent`'s own create change; " <>
        "the keys are jsonb, not attributes, so an Ash read would carry the same " <>
        "SQL as a fragment",
    "packages/axonn_engine/lib/axonn/engine/stage_runner.ex" =>
      "`Repo.transaction` around a lease release and its settle job's insert, " <>
        "so neither lands without the other",
    "packages/axonn_platform/lib/axonn/advisory_lock.ex" =>
      "takes `pg_advisory_xact_lock` inside a transaction; the lock is a " <>
        "PostgreSQL primitive with no rows and no resource to own it",
    "apps/axonn/lib/axonn/build/first_pass.ex" =>
      "a read-only share over `engine_stages` with a subquery anti-join; " <>
        "an operator report, no row is loaded",
    "apps/axonn/lib/axonn/build/run_snapshot.ex" =>
      "counts a read run's tool calls by stage and tool name, and sums its " <>
        "consumption by stage and unit, each in one grouped statement; an Ash " <>
        "aggregate cannot group, and one per key is the 2026-10-23 outage's shape",
    "apps/axonn/lib/axonn/build/hand_written.ex" =>
      "a read-only report over `engine_run_events` and `engine_stages` " <>
        "selecting two columns of an unbounded window, which no read action returns",
    "packages/axonn_engine/lib/axonn/engine/workers/raw_capture_sweep_worker.ex" =>
      "a counted DELETE of old executor recordings with a correlated anti-join " <>
        "against `record` replay pairs; no Ash bulk destroy expresses the `exists`",
    "apps/axonn/lib/axonn/studio/workers/send_held_brief_now_worker.ex" =>
      "reads this worker's live `Oban.Job` rows by `args->>'thread_id'`; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/axonn_engine/lib/axonn/engine/flow/resume.ex" =>
      "reads the executing flow-step `Oban.Job` rows a restart interrupted, by " <>
        "`attempted_at` and `args->>'flow'`; no Ash resource owns `oban_jobs`",
    "packages/axonn_engine/lib/axonn/engine/flow/stranded.ex" =>
      "reads the run ids of live flow-step `Oban.Job` rows by `args->>'run_id'`; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/axonn_observability/lib/axonn/observability/queue_depth.ex" =>
      "one grouped count of waiting `Oban.Job` rows per queue and state for the " <>
        "queue-depth poller; no Ash resource owns `oban_jobs`",
    "packages/axonn_platform/lib/axonn/tenancy/workers/resume_suspended_jobs.ex" =>
      "retries a tenant's `Oban.Job` rows a suspension cancelled, by `args->>'tenant_id'` " <>
        "and the last error, with `Oban.retry_all_jobs/2`; no Ash resource owns `oban_jobs`",
    "apps/reelsberry/lib/reelsberry/media/queue.ex" =>
      "reads a command step's `Oban.Job` row by `args->>'run_id'` and `args->>'role'` " <>
        "to report `waiting`; no Ash resource owns `oban_jobs`"
  }

  @read_then_filter %{
    "packages/axonn_app/lib/axonn_app/probe.ex" =>
      "the probe seeds a generated app's resource it knows only at run time; " <>
        "`Enum.filter/2` keeps the visitor's own row without assuming the " <>
        "resource's read action takes a filter",
    "apps/axonn/lib/axonn/design/invariants/capture_disagrees_with_run.ex" =>
      "`Enum.filter/2` compares each capture with its run, which the engine " <>
        "owns and the capture names by id only; no relationship crosses",
    "apps/axonn/lib/axonn/design/capture/effects/remove_agent_output.ex" =>
      "`Enum.filter/2` keeps the passes whose transcript the object store " <>
        "just deleted; that is a side effect per row, not a condition the " <>
        "query can hold",
    "packages/axonn_engine/lib/axonn/engine/evals/experiments/start.ex" =>
      "the read locks every experiment sharing a route, live or not, so two " <>
        "starts serialize; only then is the live one picked out",
    "packages/axonn_engine/lib/axonn/engine/stage_tools.ex" =>
      "`Enum.filter/2` keeps the run's stages before this one from the " <>
        "run's own stage list, which the code interface reads whole",
    "apps/axonn/lib/axonn/studio/design_flow/handoff.ex" =>
      "the query keeps only the variant's `:streaming` revisions; " <>
        "`Recorder.live?/1` then asks the lane `Registry` whether one is " <>
        "still recording, which the data layer cannot see",
    "apps/axonn/lib/axonn/hosting/reconcile.ex" =>
      "`Enum.count/2` over rows the query already chose, counting which " <>
        "`:mark_failed` updates succeeded; nothing is filtered out",
    "apps/axonn/lib/axonn/hosting/reap_storage.ex" =>
      "`Enum.count/2` over rows the query already chose, counting which " <>
        "`:release` updates succeeded; nothing is filtered out"
  }

  @repo_reads_nothing [
    :config,
    :in_transaction?,
    :__adapter__,
    :get_dynamic_repo,
    :put_dynamic_repo
  ]

  @in_memory [
    :filter,
    :reject,
    :find,
    :sort,
    :sort_by,
    :count,
    :take,
    :max_by,
    :min_by,
    :any?,
    :all?,
    :uniq_by
  ]

  @impl true
  def rules do
    [
      only_in(
        "raw_ecto",
        lib(),
        ast(&raw_node?/1),
        @raw_ecto,
        "reaches past Ash to Repo/Ecto; use the Ash spelling, or argue for an entry in ops/lib/gates/source_rules/ash_way.ex",
        exact: true
      ),
      only_in(
        "read_then_filter",
        lib(),
        ast(&in_memory_node?/1),
        @read_then_filter,
        "filters an Ash read in memory; put the condition in the query, or argue for an entry in ops/lib/gates/source_rules/ash_way.ex",
        exact: true
      )
    ]
  end

  @doc "Whether `source` reaches past Ash to `Repo` or `Ecto`."
  def raw?(source), do: ast(&raw_node?/1).(source) != []

  @doc "Whether `source` filters an Ash read in memory."
  def read_then_filter?(source), do: ast(&in_memory_node?/1).(source) != []

  defp raw_node?({:import, _, [{:__aliases__, _, [:Ecto, :Query]} | _]}), do: true

  defp raw_node?({{:., _, [{:__aliases__, _, [:Ecto, :Query]}, _fun]}, _, _}), do: true

  defp raw_node?({{:., _, [{:__aliases__, _, [:Ecto, :Adapters, :SQL]}, fun]}, _, _})
       when fun in [:query, :query!, :stream],
       do: true

  defp raw_node?({{:., _, [{:__aliases__, _, parts}, fun]}, _, _})
       when is_atom(fun) and fun not in @repo_reads_nothing do
    List.last(parts) == :Repo
  end

  defp raw_node?({{:., _, [{{:., _, [{:__aliases__, _, parts}, :repo]}, _, []}, fun]}, _, _})
       when is_atom(fun) and fun not in @repo_reads_nothing do
    List.last(parts) == :Resource
  end

  defp raw_node?(_), do: false

  defp in_memory_node?({:|>, _, [lhs, rhs]}), do: in_memory_call?(rhs) and read?(last_stage(lhs))

  defp in_memory_node?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, [first | _]})
       when fun in @in_memory,
       do: read?(last_stage(first))

  defp in_memory_node?(_), do: false

  defp in_memory_call?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, _}), do: fun in @in_memory
  defp in_memory_call?(_), do: false

  defp last_stage({:|>, _, [_, rhs]}), do: rhs
  defp last_stage(node), do: node

  defp read?({{:., _, [{:__aliases__, _, [:Ash]}, fun]}, _, _}), do: fun in [:read, :read!]

  defp read?({{:., _, [{:__aliases__, _, _}, fun]}, _, _}) when is_atom(fun),
    do: fun |> Atom.to_string() |> String.starts_with?("list_")

  defp read?(_), do: false
end
