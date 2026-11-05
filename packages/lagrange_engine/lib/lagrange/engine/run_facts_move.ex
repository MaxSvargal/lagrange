defmodule Lagrange.Engine.RunFactsMove do
  @moduledoc """
  Moves the facts a run and a stage still hold in their own columns to their
  new homes, and counts per column the rows whose value has none yet
  (`agents/FR-541`, `agents/FR-546`): a run's products to artifacts and its
  hosting to an attachment, a stage's account to an invocation and its
  products to artifacts, batched. The columns are read as SQL, so the move
  runs against resources that no longer declare them; a column already
  dropped has nothing to move.
  """
  @moduledoc tier: :public

  require Ash.Query
  require Logger

  alias Lagrange.Engine.Artifacts
  alias Lagrange.Engine.Invocation
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts
  alias Lagrange.Engine.Workspace

  @batch 5_000
  @terminal [:completed, :failed, :cancelled, :expired]
  @artifacts [
    settled_brief: {"brief", "r.brief IS NOT NULL"},
    shape: {"shape", "r.shape IS NOT NULL"},
    design_request: {"design_request", "r.design_request IS NOT NULL"},
    product_plan:
      {"project_plan_id",
       "EXISTS (SELECT 1 FROM project_plans p WHERE p.id = r.project_plan_id AND p.digest IS NOT NULL)"}
  ]
  @attached [
    {"sandbox_ref", "r.sandbox_ref IS NOT NULL"},
    {"sandbox_provisioned_by_run?", ~s(r."sandbox_provisioned_by_run?")},
    {"environment_id", "r.environment_id IS NOT NULL"},
    {"start_commit_sha", "r.start_commit_sha IS NOT NULL"},
    {"migrations_before", "r.migrations_before IS NOT NULL"},
    {"restore", "r.restore IS NOT NULL"},
    {"released_at", "r.released_at IS NOT NULL"},
    {"release_attempts", "r.release_attempts > 0"},
    {"release_retry_at", "r.release_retry_at IS NOT NULL"},
    {"release_failure", "r.release_failure IS NOT NULL"}
  ]
  @columns [
    {"brief", :settled_brief, "r.brief IS NOT NULL"},
    {"briefed_at", :settled_brief, "r.briefed_at IS NOT NULL AND r.brief IS NOT NULL"},
    {"render", :settled_brief, "r.render IS NOT NULL AND r.brief IS NOT NULL"},
    {"clients", :settled_brief, "cardinality(r.clients) > 0 AND r.brief IS NOT NULL"},
    {"items", :settled_brief, "cardinality(r.items) > 0 AND r.brief IS NOT NULL"},
    {"shape", :shape, "r.shape IS NOT NULL"},
    {"design_request", :design_request, "r.design_request IS NOT NULL"},
    {"project_plan_id", :product_plan, elem(@artifacts[:product_plan], 1)}
  ]
  @read ~w(brief render clients items shape design_request project_plan_id) ++
          Enum.map(@attached, &elem(&1, 0))
  @figures ~w(input_tokens output_tokens cache_read_tokens cache_write_tokens cost_usd turns tool_calls duration_ms)
  @message_columns ~w(variant_id environment_id)

  @doc """
  Runs the move, then the count check: `{:ok, line}` when every column's
  facts moved, `{:error, line}` naming each column with rows left.
  """
  @spec report(pos_integer()) :: {:ok, String.t()} | {:error, String.t()}
  def report(limit \\ @batch) do
    written = move(limit)

    case unmoved() do
      left when left == %{} ->
        {:ok, "#{written} facts moved; no column holds an unmoved fact"}

      left ->
        {:error, "#{written} facts moved; unmoved: #{describe(left)}"}
    end
  end

  @doc "Writes every unmoved fact, `limit` rows at a time; answers the facts written."
  @spec move(pos_integer()) :: non_neg_integer()
  def move(limit \\ @batch) do
    repo = Lagrange.Resource.repo()
    plan = plan(repo)

    move_runs(repo, plan, limit) + move_accounts(repo, plan, limit) +
      move_products(repo, plan, limit)
  end

  @doc "Per column, the rows holding a value with no new home; empty when all moved."
  @spec unmoved(module()) :: %{String.t() => pos_integer()}
  def unmoved(repo \\ Lagrange.Resource.repo()) do
    plan = plan(repo)

    Map.merge(
      Map.merge(count(repo, "engine_runs r", run_checks(plan)), stage_counts(repo, plan)),
      count(repo, "engine_messages m", message_checks(plan))
    )
  end

  defp describe(left),
    do: Enum.map_join(left, ", ", fn {column, count} -> "#{column} (#{count})" end)

  defp plan(repo) do
    runs = columns(repo, "engine_runs")

    %{
      runs: runs,
      stages: columns(repo, "engine_stages"),
      messages: columns(repo, "engine_messages"),
      hosted?: exists?(repo, "SELECT to_regclass('hosting_attachments') IS NOT NULL"),
      types: for({type, {column, _holds}} <- @artifacts, column in runs, do: type)
    }
  end

  defp columns(repo, table) do
    %{rows: rows} =
      repo.query!(
        "SELECT column_name FROM information_schema.columns WHERE table_name = $1",
        [table]
      )

    MapSet.new(rows, fn [name] -> name end)
  end

  defp count(_repo, _from, []), do: %{}

  defp count(repo, from, checks) do
    counts =
      Enum.map_join(checks, ", ", fn {_column, sql} -> "count(*) FILTER (WHERE #{sql})" end)

    %{rows: [row]} = repo.query!("SELECT #{counts} FROM #{from}", [])

    for {{column, _sql}, count} <- Enum.zip(checks, row),
        count > 0,
        into: %{},
        do: {column, count}
  end

  defp run_checks(plan) do
    artifacts =
      for {column, target, holds} <- @columns,
          column in plan.runs and target in plan.types,
          do: {column, "#{holds} AND NOT #{moved(target)}"}

    attached =
      for {column, holds} <- @attached,
          plan.hosted? and column in plan.runs,
          do: {column, "#{holds} AND NOT #{moved(:attachment)}"}

    artifacts ++ attached
  end

  defp message_checks(plan) do
    for column <- @message_columns,
        column in plan.messages and "addressee_ref" in plan.messages,
        do: {column, "m.#{column} IS NOT NULL AND m.addressee_ref IS NULL"}
  end

  defp stage_counts(repo, plan) do
    figures =
      for column <- @figures ++ ["unreported", "account_sessions"], column in plan.stages do
        {column, "#{holds(column)} AND #{account_pending(plan)} AND NOT #{invoiced()}"}
      end

    products =
      for field <- StageProducts.fields(),
          column = to_string(field),
          column in plan.stages,
          do: {column, "s.#{column} IS NOT NULL AND NOT #{held_product(field)}"}

    count(repo, "engine_stages s", figures ++ products)
  end

  defp holds("unreported"), do: "s.unreported IS TRUE"
  defp holds(column), do: "s.#{column} IS NOT NULL"

  defp account_pending(plan), do: "(#{account_trigger(plan)})"

  defp account_trigger(plan) do
    triggers =
      for column <- @figures ++ ["unreported"], column in plan.stages, do: holds(column)

    if triggers == [], do: "false", else: Enum.join(triggers, " OR ")
  end

  defp invoiced, do: "EXISTS (SELECT 1 FROM engine_invocations i WHERE i.stage_id = s.id)"

  defp held_product(field),
    do:
      "EXISTS (SELECT 1 FROM engine_artifacts a WHERE a.stage_id = s.id AND a.type = '#{StageProducts.type(field)}')"

  defp move_runs(repo, plan, limit) do
    if pending(plan) == [] do
      0
    else
      repo
      |> tenants(plan)
      |> Enum.reduce(0, &(&2 + move_tenant(repo, plan, &1, nil, limit, 0)))
    end
  end

  defp move_tenant(repo, plan, tenant_id, after_id, limit, written) do
    case page(repo, plan, tenant_id, after_id, limit) do
      [] ->
        written

      rows ->
        count = write(rows, plan)
        last = rows |> List.last() |> Map.fetch!(:id)
        move_tenant(repo, plan, tenant_id, last, limit, written + count)
    end
  end

  defp tenants(repo, plan) do
    %{rows: rows} =
      repo.query!(
        "SELECT DISTINCT r.tenant_id FROM engine_runs r WHERE #{Enum.join(pending(plan), " OR ")}",
        []
      )

    Enum.map(rows, fn [tenant_id] -> tenant_id end)
  end

  defp page(repo, plan, tenant_id, after_id, limit) do
    read = Enum.filter(@read, &(&1 in plan.runs))
    select = Enum.map_join(read, ", ", &~s(r."#{&1}"))
    select = if select == "", do: "", else: ", " <> select

    %{rows: rows} =
      repo.query!(
        """
        SELECT r.id#{select} FROM engine_runs r
        WHERE r.tenant_id = $1 AND ($2::uuid IS NULL OR r.id > $2) AND (#{Enum.join(pending(plan), " OR ")})
        ORDER BY r.id LIMIT $3
        """,
        [tenant_id, after_id, limit]
      )

    nils = Map.new(@read, &{String.to_atom(&1), nil})

    Enum.map(rows, fn [id | values] ->
      read
      |> Enum.map(&String.to_atom/1)
      |> Enum.zip(values)
      |> Map.new()
      |> then(&Map.merge(nils, &1))
      |> Map.update!(:project_plan_id, &(&1 && Ecto.UUID.load!(&1)))
      |> Map.put(:id, id)
    end)
  end

  defp pending(plan) do
    artifacts =
      for {type, {_column, holds}} <- @artifacts,
          type in plan.types,
          do: "(#{holds} AND NOT #{moved(type)})"

    attached =
      for {column, holds} <- @attached, plan.hosted? and column in plan.runs, do: holds

    if attached == [],
      do: artifacts,
      else: artifacts ++ ["((#{Enum.join(attached, " OR ")}) AND NOT #{moved(:attachment)})"]
  end

  defp write(rows, plan) do
    ids = Enum.map(rows, &Ecto.UUID.load!(&1.id))
    held = held(ids, plan.types)

    runs =
      Run
      |> Ash.Query.filter(id in ^ids)
      |> Ash.read!(authorize?: false)
      |> Map.new(&{&1.id, &1})

    merged =
      for row <- rows,
          run = runs[Ecto.UUID.load!(row.id)],
          run,
          do: Map.merge(run, Map.delete(row, :id))

    artifacts = Enum.sum(Enum.map(merged, &record_artifacts(&1, held, plan.types)))
    artifacts + if(plan.hosted?, do: attach(merged), else: 0)
  end

  defp record_artifacts(run, held, types) do
    Enum.count(types, fn type ->
      not MapSet.member?(held, {run.id, type}) and record(run, type)
    end)
  end

  defp record(run, type) do
    case Artifacts.record_durable(run, run, type) do
      {:ok, :none} ->
        false

      {:ok, _artifact} ->
        true

      {:error, reason} ->
        Logger.warning("run #{run.id}: #{type} not moved: #{inspect(reason)}")
        false
    end
  end

  defp held(_run_ids, []), do: MapSet.new()

  defp held(run_ids, types) do
    Lagrange.Engine.Artifact
    |> Ash.Query.filter(run_id in ^run_ids and type in ^types)
    |> Ash.Query.select([:run_id, :type])
    |> Ash.read!(authorize?: false)
    |> MapSet.new(&{&1.run_id, &1.type})
  end

  defp attach(runs) do
    rows = for run <- runs, attached?(run), do: attachment(run)

    case Workspace.backfill_holders(rows, authorize?: false) do
      {:ok, written} ->
        written

      {:error, reason} ->
        Logger.warning("run attachments not moved: #{inspect(reason)}")
        0
    end
  end

  defp attached?(run) do
    Enum.any?(
      [
        run.sandbox_ref,
        run.environment_id,
        run.start_commit_sha,
        run.migrations_before,
        run.restore,
        run.released_at,
        run.release_retry_at,
        run.release_failure
      ],
      &(not is_nil(&1))
    ) or run.sandbox_provisioned_by_run? == true or (run.release_attempts || 0) > 0
  end

  defp attachment(run) do
    run
    |> Map.take([:environment_id, :sandbox_ref, :start_commit_sha, :migrations_before, :restore])
    |> Map.merge(%{
      owner_ref: run.tenant_id,
      holder_ref: run.id,
      provisioned?: run.sandbox_provisioned_by_run? == true
    })
    |> Map.merge(attached(run))
    |> Map.merge(ending(run))
  end

  defp attached(%{state: :admitted}), do: %{}
  defp attached(run), do: %{attached_at: run.started_at || run.admitted_at || run.inserted_at}

  defp ending(%{state: state} = run) when state in @terminal do
    detached_at = run.terminated_at || run.updated_at

    if state == :cancelled and is_nil(run.released_at) and not is_nil(run.sandbox_ref) do
      attempts = run.release_attempts || 0

      %{
        detached_at: detached_at,
        release_attempts: attempts,
        release_retry_at: if(attempts == 0, do: detached_at, else: run.release_retry_at),
        release_failure: run.release_failure
      }
    else
      %{detached_at: detached_at, released_at: run.released_at || detached_at}
    end
  end

  defp ending(_live), do: %{}

  defp move_accounts(repo, plan, limit) do
    columns = for column <- @figures ++ ["unreported"], column in plan.stages, do: column

    if columns == [],
      do: 0,
      else: account_pages(repo, plan, columns, nil, limit, 0)
  end

  defp account_pages(repo, plan, columns, after_id, limit, written) do
    case stage_page(
           repo,
           columns,
           after_id,
           limit,
           account_pending(plan) <> " AND NOT #{invoiced()}"
         ) do
      [] ->
        written

      rows ->
        stages = stages(rows)
        {:ok, count} = invocations(stages)
        last = rows |> List.last() |> Map.fetch!(:id)
        account_pages(repo, plan, columns, last, limit, written + count)
    end
  end

  defp stage_page(repo, columns, after_id, limit, where) do
    select = Enum.map_join(columns, ", ", &~s(s."#{&1}"))

    %{rows: rows} =
      repo.query!(
        """
        SELECT s.id, #{select} FROM engine_stages s
        WHERE ($1::uuid IS NULL OR s.id > $1) AND (#{where})
        ORDER BY s.id LIMIT $2
        """,
        [after_id, limit]
      )

    atoms = Enum.map(columns, &String.to_atom/1)

    Enum.map(rows, fn [id | values] ->
      atoms |> Enum.zip(values) |> Map.new() |> Map.put(:id, id)
    end)
  end

  defp stages(rows) do
    ids = Enum.map(rows, &Ecto.UUID.load!(&1.id))

    stages =
      Stage
      |> Ash.Query.filter(id in ^ids)
      |> Ash.read!(authorize?: false)
      |> Map.new(&{&1.id, &1})

    for row <- rows,
        stage = stages[Ecto.UUID.load!(row.id)],
        stage,
        do: Map.merge(stage, Map.delete(row, :id))
  end

  defp invocations(stages) do
    stages
    |> Enum.map(&invocation/1)
    |> Ash.bulk_create(Invocation, :record,
      authorize?: false,
      return_errors?: true,
      stop_on_error?: true
    )
    |> case do
      %Ash.BulkResult{status: :success} ->
        {:ok, length(stages)}

      %Ash.BulkResult{errors: errors} ->
        raise ArgumentError, "invocation move failed: #{inspect(errors)}"
    end
  end

  defp invocation(stage) do
    stage
    |> Map.take(Enum.map(@figures, &String.to_atom/1))
    |> Map.merge(%{
      run_id: stage.run_id,
      stage_id: stage.id,
      executor_id: "backfill",
      version: "backfill",
      operation: "backfill",
      request_key: "backfill:#{stage.id}",
      origin: :backfill,
      outcome: if(stage.outcome in [nil, :ok], do: :ok, else: :failed),
      reported?: Map.get(stage, :unreported) != true,
      started_at: stage.started_at || stage.inserted_at
    })
  end

  defp move_products(repo, plan, limit) do
    fields = for field <- StageProducts.fields(), to_string(field) in plan.stages, do: field

    if fields == [],
      do: 0,
      else: product_pages(repo, fields, nil, limit, 0)
  end

  defp product_pages(repo, fields, after_id, limit, written) do
    where =
      Enum.map_join(fields, " OR ", &"(s.#{&1} IS NOT NULL AND NOT #{held_product(&1)})")

    case stage_page(repo, Enum.map(fields, &to_string/1), after_id, limit, where) do
      [] ->
        written

      rows ->
        count = rows |> stages() |> record_products(fields)
        last = rows |> List.last() |> Map.fetch!(:id)
        product_pages(repo, fields, last, limit, written + count)
    end
  end

  defp record_products(stages, fields) do
    ids = Enum.map(stages, & &1.id)
    held = held_products(ids)

    runs =
      Run
      |> Ash.Query.filter(id in ^Enum.uniq(Enum.map(stages, & &1.run_id)))
      |> Ash.read!(authorize?: false)
      |> Map.new(&{&1.id, &1})

    for stage <- stages,
        run = runs[stage.run_id],
        run,
        field <- fields,
        not is_nil(Map.get(stage, field)),
        not MapSet.member?(held, {stage.id, StageProducts.type(field)}),
        reduce: 0 do
      count -> if record_product(run, stage, field), do: count + 1, else: count
    end
  end

  defp record_product(run, stage, field) do
    type = StageProducts.type(field)

    case Artifacts.record_durable(run, stage, type) do
      {:ok, :none} ->
        false

      {:ok, artifact} ->
        date_artifact(artifact, stage)
        true

      {:error, reason} ->
        Logger.warning("stage #{stage.id}: #{type} not moved: #{inspect(reason)}")
        false
    end
  end

  defp date_artifact(artifact, stage) do
    repo = Lagrange.Resource.repo()

    if stage.finished_at do
      repo.query!(
        "UPDATE engine_artifacts a SET inserted_at = s.finished_at FROM engine_stages s WHERE a.id = $1 AND s.id = a.stage_id",
        [Ecto.UUID.dump!(artifact.id)]
      )
    end
  end

  defp held_products(stage_ids) do
    types = Enum.map(StageProducts.fields(), &StageProducts.type/1)

    Lagrange.Engine.Artifact
    |> Ash.Query.filter(stage_id in ^stage_ids and type in ^types)
    |> Ash.Query.select([:stage_id, :type])
    |> Ash.read!(authorize?: false)
    |> MapSet.new(&{&1.stage_id, &1.type})
  end

  defp moved(:attachment),
    do: "EXISTS (SELECT 1 FROM hosting_attachments a WHERE a.holder_ref = r.id)"

  defp moved(type),
    do: "EXISTS (SELECT 1 FROM engine_artifacts a WHERE a.run_id = r.id AND a.type = '#{type}')"

  defp exists?(repo, sql) do
    case repo.query!(sql, []) do
      %{rows: [[false]]} -> false
      %{rows: [_ | _]} -> true
      %{rows: []} -> false
    end
  end
end
