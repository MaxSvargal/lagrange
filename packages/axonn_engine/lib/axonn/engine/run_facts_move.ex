defmodule Axonn.Engine.RunFactsMove do
  @moduledoc """
  Moves the product facts a run still holds in its own columns to its
  artifacts and hosting attachment, batched per tenant, and counts per
  column the runs whose value has no fact yet (`agents/FR-541`). The columns
  are read as SQL, so the move runs against a resource that no longer
  declares them; once they are dropped there is nothing to move.
  """

  require Ash.Query
  require Logger

  alias Axonn.Engine.Artifacts
  alias Axonn.Engine.Run
  alias Axonn.Engine.Workspace

  @batch 5_000
  @terminal [:completed, :failed, :cancelled, :expired]
  @read ~w(brief render clients items shape design_request project_plan_id sandbox_ref sandbox_provisioned_by_run?)
  @artifacts [
    settled_brief: "r.brief IS NOT NULL",
    shape: "r.shape IS NOT NULL",
    design_request: "r.design_request IS NOT NULL",
    product_plan:
      "EXISTS (SELECT 1 FROM project_plans p WHERE p.id = r.project_plan_id AND p.digest IS NOT NULL)"
  ]
  @columns [
    {"brief", :settled_brief, "r.brief IS NOT NULL"},
    {"briefed_at", :settled_brief, "r.briefed_at IS NOT NULL AND r.brief IS NOT NULL"},
    {"render", :settled_brief, "r.render IS NOT NULL AND r.brief IS NOT NULL"},
    {"clients", :settled_brief, "cardinality(r.clients) > 0 AND r.brief IS NOT NULL"},
    {"items", :settled_brief, "cardinality(r.items) > 0 AND r.brief IS NOT NULL"},
    {"shape", :shape, "r.shape IS NOT NULL"},
    {"design_request", :design_request, "r.design_request IS NOT NULL"},
    {"project_plan_id", :product_plan, @artifacts[:product_plan]},
    {"sandbox_ref", :attachment, "r.sandbox_ref IS NOT NULL"},
    {"sandbox_provisioned_by_run?", :attachment, ~s(r."sandbox_provisioned_by_run?")}
  ]

  @doc """
  Runs the move, then the count check: `{:ok, line}` when every column's
  facts moved, `{:error, line}` naming each column with runs left.
  """
  @spec report(pos_integer()) :: {:ok, String.t()} | {:error, String.t()}
  def report(limit \\ @batch) do
    written = move(limit)

    case unmoved() do
      left when left == %{} ->
        {:ok, "#{written} run facts moved; no column holds an unmoved fact"}

      left ->
        {:error, "#{written} run facts moved; unmoved: #{describe(left)}"}
    end
  end

  @doc "Writes every unmoved fact, `limit` runs of a tenant at a time; answers the facts written."
  @spec move(pos_integer()) :: non_neg_integer()
  def move(limit \\ @batch) do
    repo = Axonn.Resource.repo()

    if columns?(repo) do
      hosted? = hosted?(repo)

      repo
      |> tenants(hosted?)
      |> Enum.reduce(0, &(&2 + move_tenant(repo, &1, hosted?, nil, limit, 0)))
    else
      0
    end
  end

  @doc "Per column, the runs holding a value with no fact for it; empty when all moved."
  @spec unmoved(module()) :: %{String.t() => pos_integer()}
  def unmoved(repo \\ Axonn.Resource.repo()) do
    if columns?(repo) do
      hosted? = hosted?(repo)

      columns =
        for {_column, target, _holds} = column <- @columns,
            hosted? or target != :attachment,
            do: column

      counts =
        Enum.map_join(columns, ", ", fn {_column, target, holds} ->
          "count(*) FILTER (WHERE #{holds} AND NOT #{moved(target)})"
        end)

      %{rows: [row]} = repo.query!("SELECT #{counts} FROM engine_runs r", [])

      for {{column, _target, _holds}, count} <- Enum.zip(columns, row),
          count > 0,
          into: %{},
          do: {column, count}
    else
      %{}
    end
  end

  defp describe(left),
    do: Enum.map_join(left, ", ", fn {column, count} -> "#{column} (#{count})" end)

  defp move_tenant(repo, tenant_id, hosted?, after_id, limit, written) do
    case page(repo, tenant_id, hosted?, after_id, limit) do
      [] ->
        written

      rows ->
        count = write(rows, hosted?)
        last = rows |> List.last() |> Map.fetch!(:id)
        move_tenant(repo, tenant_id, hosted?, last, limit, written + count)
    end
  end

  defp tenants(repo, hosted?) do
    %{rows: rows} =
      repo.query!("SELECT DISTINCT r.tenant_id FROM engine_runs r WHERE #{pending(hosted?)}", [])

    Enum.map(rows, fn [tenant_id] -> tenant_id end)
  end

  defp page(repo, tenant_id, hosted?, after_id, limit) do
    select = Enum.map_join(@read, ", ", &~s(r."#{&1}"))

    %{rows: rows} =
      repo.query!(
        """
        SELECT r.id, #{select} FROM engine_runs r
        WHERE r.tenant_id = $1 AND ($2::uuid IS NULL OR r.id > $2) AND (#{pending(hosted?)})
        ORDER BY r.id LIMIT $3
        """,
        [tenant_id, after_id, limit]
      )

    Enum.map(rows, fn [id | values] ->
      @read
      |> Enum.map(&String.to_atom/1)
      |> Enum.zip(values)
      |> Map.new()
      |> Map.update!(:project_plan_id, &(&1 && Ecto.UUID.load!(&1)))
      |> Map.put(:id, id)
    end)
  end

  defp write(rows, hosted?) do
    ids = Enum.map(rows, &Ecto.UUID.load!(&1.id))
    held = held(ids)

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

    artifacts = Enum.sum(Enum.map(merged, &record_artifacts(&1, held)))
    artifacts + if(hosted?, do: attach(merged), else: 0)
  end

  defp record_artifacts(run, held) do
    Enum.count(Keyword.keys(@artifacts), fn type ->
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

  defp held(run_ids) do
    types = Keyword.keys(@artifacts)

    Axonn.Engine.Artifact
    |> Ash.Query.filter(run_id in ^run_ids and type in ^types)
    |> Ash.Query.select([:run_id, :type])
    |> Ash.read!(authorize?: false)
    |> MapSet.new(&{&1.run_id, &1.type})
  end

  defp attach(runs) do
    rows =
      for run <- runs,
          not is_nil(run.sandbox_ref) or not is_nil(run.environment_id) or
            run.sandbox_provisioned_by_run? == true,
          do: attachment(run)

    case Workspace.backfill_holders(rows, authorize?: false) do
      {:ok, written} ->
        written

      {:error, reason} ->
        Logger.warning("run attachments not moved: #{inspect(reason)}")
        0
    end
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

  defp pending(hosted?) do
    artifacts = for {type, holds} <- @artifacts, do: "(#{holds} AND NOT #{moved(type)})"

    attachment =
      if hosted?,
        do: [
          ~s{((r.sandbox_ref IS NOT NULL OR r.environment_id IS NOT NULL OR r."sandbox_provisioned_by_run?") AND NOT #{moved(:attachment)})}
        ],
        else: []

    Enum.join(artifacts ++ attachment, " OR ")
  end

  defp moved(:attachment),
    do: "EXISTS (SELECT 1 FROM hosting_attachments a WHERE a.holder_ref = r.id)"

  defp moved(type),
    do: "EXISTS (SELECT 1 FROM engine_artifacts a WHERE a.run_id = r.id AND a.type = '#{type}')"

  defp columns?(repo),
    do:
      exists?(
        repo,
        "SELECT 1 FROM information_schema.columns WHERE table_name = 'engine_runs' AND column_name = 'brief'"
      )

  defp hosted?(repo), do: exists?(repo, "SELECT to_regclass('hosting_attachments') IS NOT NULL")

  defp exists?(repo, sql) do
    case repo.query!(sql, []) do
      %{rows: [[false]]} -> false
      %{rows: [_ | _]} -> true
      %{rows: []} -> false
    end
  end
end
