defmodule Lagrange.Engine.Flow.Runner.Record do
  @moduledoc """
  The stage rows and the transaction of `Lagrange.Engine.Flow.Runner`
  (`agents/FR-461`): a step's row and key, the buffered rows of pure steps,
  the next job, and the run's state read from its finished stages.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Digest
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Run.Changes.RecordActor
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts

  @resources [Run, RunEvent, Stage]

  @doc false
  def record!(ctx, step, attrs) do
    ctx
    |> row(step, attrs)
    |> Engine.record_step!(scope: ctx.scope)
  end

  @doc false
  def row(ctx, step, attrs) do
    Map.merge(
      %{
        run_id: ctx.run.id,
        role: step.name,
        attempt: ctx.attempt,
        item: ctx.item,
        variant: Map.get(ctx, :variant),
        step_kind: :step,
        input: if(ctx.patch == %{}, do: %{}, else: %{"patch" => ctx.patch}),
        key: if(step.kind == :step, do: key(ctx, step)),
        outcome: :ok,
        finished_at: Clock.now(),
        actor_ref: RecordActor.reference(ctx.scope.actor, ctx.run.tenant_id),
        action_ref: action_ref(step.executor)
      },
      attrs
    )
  end

  defp action_ref({:action, resource, action}),
    do: %{"resource" => inspect(resource), "action" => to_string(action)}

  defp action_ref(_executor), do: nil

  @doc false
  def key(ctx, step) do
    reads = Enum.map(step.inputs || [], &to_string/1)

    Digest.canonical(%{
      "step" => to_string(step.name),
      "version" => version(step),
      "input" => ctx.state["input"],
      "item" => ctx.state["item"],
      "reads" => Map.take(ctx.state, reads)
    })
  end

  @doc false
  def version(%Step{executor: {:run, module}}) do
    if Code.ensure_loaded?(module) and function_exported?(module, :version, 0),
      do: inspect(module.version()),
      else: nil
  end

  def version(_step), do: nil

  @doc false
  def flush(_ctx, []), do: :ok

  def flush(ctx, buffer) do
    rows =
      buffer
      |> Enum.reverse()
      |> Enum.map(fn {step, output, started} ->
        row(ctx, step, %{output: output, started_at: started})
      end)

    %Ash.BulkResult{status: :success} =
      Ash.bulk_create(rows, Stage, :record_step,
        scope: ctx.scope,
        return_errors?: true,
        stop_on_error?: true
      )

    :ok
  end

  @doc false
  def complete!(ctx) do
    {:ok, _run} = Engine.complete_run(ctx.run, %{}, scope: ctx.scope)
    :ok
  end

  @doc false
  def enqueue!(run_id, step, opts \\ []) do
    {:ok, job} = Runner.enqueue(run_id, step, opts)
    job
  end

  @doc false
  def transact(fun) do
    case Events.transact(@resources, fn -> {:ok, fun.()} end) do
      {:ok, _done} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  @doc false
  def stage(run_id, %Step{name: name, was: was}, item, variant) do
    roles = [name | was]

    Stage
    |> Ash.Query.filter(run_id == ^run_id and role in ^roles)
    |> at_item(item)
    |> at_variant(variant)
    |> Ash.Query.sort(attempt: :desc, inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!(authorize?: false)
  end

  defp at_item(query, nil), do: Ash.Query.filter(query, is_nil(item))
  defp at_item(query, item), do: Ash.Query.filter(query, item == ^item)

  defp at_variant(query, nil), do: Ash.Query.filter(query, is_nil(variant))
  defp at_variant(query, variant), do: Ash.Query.filter(query, variant == ^variant)

  @doc false
  def state(run, module) do
    run_id = run.id

    Stage
    |> Ash.Query.filter(
      run_id == ^run_id and not is_nil(finished_at) and is_nil(item) and is_nil(variant)
    )
    |> Ash.Query.distinct([:role])
    |> Ash.Query.distinct_sort(inserted_at: :desc, id: :desc)
    |> Ash.Query.select([:id, :role, :step_kind])
    |> Ash.read!(authorize?: false)
    |> then(fn stages ->
      outputs = stages |> Enum.map(& &1.id) |> StageProducts.of(:output)

      Map.new(stages, &{current_name(module, &1.role), result_of(&1.step_kind, outputs[&1.id])})
    end)
    |> then(&Map.merge(%{"input" => run.input}, &1))
  end

  defp current_name(module, role) do
    case Info.resolve(module, role) do
      {:step, step} -> to_string(step.name)
      _other -> to_string(role)
    end
  end

  defp result_of(:map, %{"results" => results}), do: results
  defp result_of(_kind, output), do: output
end
