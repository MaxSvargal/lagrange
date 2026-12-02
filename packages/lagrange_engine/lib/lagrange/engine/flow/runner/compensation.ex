defmodule Lagrange.Engine.Flow.Runner.Compensation do
  @moduledoc """
  Undoes a failed flow run's finished steps, newest first, each by its
  step's compensation with the step's attempts (`agents/FR-463`,
  `engine/FR-571`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts

  @doc false
  @spec compensate_failed(map(), Run.t()) :: :ok
  def compensate_failed(ctx, run) do
    run
    |> compensable()
    |> Enum.each(fn {done, stage} -> compensate(ctx, done, stage, 1) end)
  end

  defp finished(run_id) do
    Stage
    |> Ash.Query.filter(run_id == ^run_id and not is_nil(finished_at) and is_nil(item))
    |> Ash.Query.sort(inserted_at: :desc, id: :desc)
    |> Ash.read!(authorize?: false)
  end

  @doc false
  # The finished steps of `run` that declare a compensation, newest first, each
  # with its stage: what a failed run undoes, in the order it undoes them. `[]`
  # for a run that is no flow's, or whose flow is not registered.
  @spec compensable(Run.t()) :: [{Step.t(), Stage.t()}]
  def compensable(%Run{origin: :flow} = run) do
    case Runner.module(run) do
      {:ok, module} ->
        for stage <- finished(run.id),
            {:step, %Step{compensate: undo} = step} <- [Info.resolve(module, stage.role)],
            not is_nil(undo),
            do: {step, stage}

      _unknown_flow ->
        []
    end
  end

  def compensable(%Run{}), do: []

  @doc false
  # Runs `stage`'s compensation as `scope`, with the step's attempts, and records
  # its result as a `:step_compensated` or `:compensation_failed` run event
  # (`engine/FR-571`).
  @spec compensate_as(Run.t(), Lagrange.Scope.t(), Step.t(), Stage.t()) :: :ok
  def compensate_as(%Run{} = run, scope, %Step{} = step, %Stage{} = stage) do
    # `step` came from `compensable/1`, so the run's flow is registered.
    {:ok, module} = Runner.module(run)

    compensate(
      %{run: run, module: module, scope: scope, attempt: 1, item: nil, after_end: true},
      step,
      stage,
      1
    )
  end

  defp compensate(ctx, step, stage, attempt) do
    context = Runner.context(%{ctx | attempt: attempt}, step, stage.started_at)

    outcome =
      try do
        step.compensate.compensate(StageProducts.get(stage, :output), context)
      rescue
        error -> {:retry, Exception.message(error)}
      end

    case outcome do
      ok when ok == :ok or elem(ok, 0) == :ok ->
        emit_event(ctx, :step_compensated, %{"step" => to_string(step.name)})

      _failure when attempt < step.attempts ->
        compensate(ctx, step, stage, attempt + 1)

      {_kind, reason} ->
        emit_event(ctx, :compensation_failed, %{
          "step" => to_string(step.name),
          "reason" => describe(reason)
        })

      other ->
        emit_event(ctx, :compensation_failed, %{
          "step" => to_string(step.name),
          "reason" => describe(other)
        })
    end
  end

  defp emit_event(ctx, kind, payload) do
    Engine.emit_run_event!(%{run_id: ctx.run.id, kind: kind, payload: payload},
      authorize?: false,
      context: %{compensation_after_end: Map.get(ctx, :after_end, false)}
    )

    :ok
  end

  @doc false
  def describe(reason) when is_binary(reason), do: reason
  def describe(reason), do: inspect(reason)
end
