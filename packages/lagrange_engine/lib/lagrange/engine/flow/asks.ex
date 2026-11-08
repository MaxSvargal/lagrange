defmodule Lagrange.Engine.Flow.Asks do
  @moduledoc """
  What an answer to a flow step's `ask:` does (`agents/FR-476`–`FR-479`):
  approve or skip the step, run it again with a patch, replace its result,
  choose one of its variants, or roll the run back to an upstream step and
  mark what read it stale. Called by `Lagrange.Engine.Gates` inside the
  decision's transaction, once the gate is decided.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Flow.Graph
  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts

  @doc "Whether `gate` is the `ask:` of the flow step `stage` recorded."
  @spec asked?(map(), Stage.t(), map()) :: boolean()
  def asked?(run, %Stage{role: role}, gate) do
    case step(run, role) do
      {:ok, %{ask: kind}} -> kind == gate.kind
      _other -> false
    end
  end

  @doc "The decision with the id of the person who gave it."
  @spec attributed(map(), keyword()) :: map()
  def attributed(decision, opts) do
    case opts |> Keyword.get(:scope) |> actor_id() do
      nil -> decision
      id -> Map.put(decision, "actor", id)
    end
  end

  @doc "Moves the run on as the decided action's effect says."
  @spec effect(term(), map(), map(), Stage.t(), map(), keyword()) ::
          {:ok, map()} | {:error, term()}
  def effect(:resume, gate, run, %Stage{variant: variant} = stage, decision, opts)
      when is_integer(variant) do
    chosen = chosen(stage, decision["variant"])

    Engine.record_step!(
      %{
        run_id: run.id,
        role: stage.role,
        attempt: stage.attempt,
        item: stage.item,
        input: Map.put(chosen.input || %{}, "variant", chosen.variant),
        output: StageProducts.get(chosen, :output),
        key: chosen.key,
        reused_from_stage_id: chosen.id,
        step_kind: :step,
        outcome: :ok,
        started_at: Clock.now(),
        finished_at: Clock.now()
      },
      authorize?: false
    )

    stale!(run, stage.role)
    go_on(gate, run, stage.role, stage.item, opts)
  end

  def effect(effect, gate, run, stage, _decision, opts) when effect in [:resume, :skip],
    do: go_on(gate, run, stage.role, stage.item, opts)

  def effect({:rerun, keys}, gate, run, stage, decision, opts) do
    patch = Map.take(decision, Enum.map(keys, &to_string/1))
    stale!(run, stage.role)

    with {:ok, run} <- Gates.resumed(run, %{current_stage: stage.role}, opts),
         {:ok, _event} <- Gates.emit_decided(gate, %{resumed_at: stage.role}, opts),
         {:ok, _job} <-
           Runner.enqueue(run.id, stage.role,
             attempt: stage.attempt + 1,
             item: stage.item,
             patch: patch,
             sweep: true
           ) do
      {:ok, run}
    end
  end

  def effect({:replace, key}, gate, run, stage, decision, opts) do
    name = to_string(key)

    Engine.record_step!(
      %{
        run_id: run.id,
        role: stage.role,
        attempt: stage.attempt + 1,
        item: stage.item,
        input: %{"replaced" => true, "action" => decision["action"], "actor" => decision["actor"]},
        output: %{name => decision[name]},
        step_kind: :step,
        outcome: :ok,
        started_at: Clock.now(),
        finished_at: Clock.now()
      },
      authorize?: false
    )

    stale!(run, stage.role)
    go_on(gate, run, stage.role, stage.item, opts)
  end

  def effect(:rollback, gate, run, _stage, decision, opts) do
    target = String.to_existing_atom(decision["rollback_to"])
    stale!(run, target)

    with {:ok, run} <- Gates.resumed(run, %{current_stage: target}, opts),
         {:ok, _event} <- Gates.emit_decided(gate, %{resumed_at: target}, opts) do
      reopen(run, target, opts)
    end
  end

  defp reopen(run, target, _opts) do
    {:ok, step} = step(run, target)

    case {step.ask, latest(run.id, target)} do
      {kind, %Stage{} = stage} when not is_nil(kind) ->
        with {:ok, _gate} <- Gates.open(stage, kind, authorize?: false), do: {:ok, run}

      _approved ->
        with {:ok, _job} <- Runner.enqueue(run.id, target, sweep: true),
             do: {:ok, run}
    end
  end

  defp go_on(gate, run, role, item, opts) do
    with {:ok, run} <- Gates.resumed(run, %{current_stage: role}, opts),
         {:ok, _event} <- Gates.emit_decided(gate, %{resumed_at: role}, opts),
         {:ok, _job} <- Runner.enqueue(run.id, role, item: item, sweep: true) do
      {:ok, run}
    end
  end

  @doc """
  A choice's options read from the open gate's stage: the steps upstream of
  the asking step that have run, or the asking step's variants.
  """
  @spec options(:upstream | :variants, map(), map() | nil) :: [map()]
  def options(from, run, %{stage_id: stage_id}) when is_binary(stage_id) do
    with {:ok, stage} <- Ash.get(Stage, stage_id, authorize?: false),
         {:ok, module} <- Pipelines.fetch(run.pipeline) do
      listed(from, run, module, stage)
    else
      _unreadable -> []
    end
  end

  def options(_from, _run, _gate), do: []

  defp listed(:upstream, run, module, stage) do
    top = Info.steps(module)
    name = (Info.map_of(module, stage.role) || %{name: stage.role}).name
    ran = run.id |> finished() |> MapSet.new(& &1.role)

    for upstream <- Graph.upstream(top, name), MapSet.member?(ran, upstream) do
      {:ok, step} = Info.step(module, upstream)
      %{id: to_string(upstream), label: step.label || words(upstream), preview: nil}
    end
  end

  defp listed(:variants, _run, _module, stage) do
    for variant <- variants(stage) do
      %{
        id: to_string(variant.variant),
        label: "Variant #{variant.variant + 1}",
        preview: StageProducts.get(variant, :output)
      }
    end
  end

  @doc "The variant rows of the attempt `stage` belongs to, in order."
  @spec variants(Stage.t()) :: [Stage.t()]
  def variants(%Stage{run_id: run_id, role: role, attempt: attempt}) do
    Stage
    |> Ash.Query.filter(
      run_id == ^run_id and role == ^role and attempt == ^attempt and not is_nil(variant) and
        not is_nil(finished_at)
    )
    |> Ash.Query.sort(variant: :asc)
    |> Ash.read!(authorize?: false)
    |> StageProducts.load()
  end

  defp chosen(stage, id) do
    Enum.find(variants(stage), &(to_string(&1.variant) == to_string(id)))
  end

  defp stale!(run, target) do
    {:ok, module} = Pipelines.fetch(run.pipeline)
    names = module |> Info.steps() |> Graph.dependants(target) |> MapSet.new()

    for stage <- finished(run.id), MapSet.member?(names, stage.role), is_nil(stage.stale_at) do
      Engine.mark_stale!(stage, authorize?: false)
    end

    :ok
  end

  defp finished(run_id) do
    Stage
    |> Ash.Query.filter(
      run_id == ^run_id and is_nil(item) and is_nil(variant) and not is_nil(finished_at)
    )
    |> Ash.Query.sort(attempt: :asc, inserted_at: :asc)
    |> Ash.read!(authorize?: false)
    |> Map.new(&{&1.role, &1})
    |> Map.values()
  end

  defp latest(run_id, role) do
    Stage
    |> Ash.Query.filter(
      run_id == ^run_id and role == ^role and is_nil(item) and is_nil(variant) and
        not is_nil(finished_at)
    )
    |> Ash.Query.sort(attempt: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!(authorize?: false)
  end

  defp step(run, role) do
    with {:ok, module} <- Pipelines.fetch(run.pipeline),
         true <- Info.native?(module) do
      Info.step(module, role)
    else
      _not_a_flow -> :error
    end
  end

  defp actor_id(%{actor: %{id: id}}), do: id
  defp actor_id(_scope), do: nil

  defp words(name), do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()
end
