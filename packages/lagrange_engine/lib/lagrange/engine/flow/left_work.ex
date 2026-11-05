defmodule Lagrange.Engine.Flow.LeftWork do
  @moduledoc """
  `Run.compensate`: the work a run whose person left kept done
  (`engine/FR-571`). Such a run fails with `"compensation_pending"` in its
  failure detail, naming the finished steps that declare a compensation,
  newest first, and none of them is undone, since no one may act for the
  person who left.

  A member of the run's tenant whom the run's policies permit undoes them.
  The caller is checked as a step's actor is, through
  `Lagrange.Engine.Roles.Context.step_scope/1`, and each compensation runs
  as that caller, with its step's attempts. The terminal event is never
  rewritten: each result is a `:step_compensated` or `:compensation_failed`
  run event, written under the run's lock once the compensation answered,
  and the detail the call answers is the terminal detail with those results
  applied. A second call finds nothing pending and runs nothing.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Roles.Context, as: RoleContext
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Run.Changes.RecordActor
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Stage

  @impl true
  def run(input, _opts, context) do
    # The run is read as the caller, with the scope's context the read policies
    # compare against; Ash's own `:private` part stays with this action.
    opts =
      Keyword.put(Ash.Context.to_opts(context), :context, Map.delete(input.context, :private))

    with {:ok, run} <- Ash.get(Run, input.arguments.run_id, opts),
         {:ok, scope} <- as_member(run, context.actor) do
      for {step, stage} <- Runner.compensable(run),
          to_string(step.name) in pending(run.id),
          do: undo(run, scope, step, stage)

      {:ok, detail(run.id)}
    end
  end

  @doc """
  The run's failure detail with the compensations run since it failed applied:
  `"compensated"` and `"compensation_failed"` name the steps undone or not,
  and `"compensation_pending"` keeps the rest.
  """
  @spec detail(Ash.UUID.t()) :: map()
  def detail(run_id) do
    {detail, done, failed} =
      run_id
      |> Engine.list_events_for_run!(authorize?: false)
      |> Enum.reduce({%{}, [], []}, &result/2)

    Map.merge(detail, %{
      "compensation_pending" => Map.get(detail, "compensation_pending", []) -- (done ++ failed),
      "compensated" => done,
      "compensation_failed" => failed
    })
  end

  # A run can carry two terminal events: the last one's detail counts, and only
  # the results written after it.
  defp result(%RunEvent{kind: :terminal, payload: payload}, _acc),
    do: {Map.get(payload, "detail") || %{}, [], []}

  defp result(
         %RunEvent{kind: :step_compensated, payload: %{"step" => step}},
         {detail, done, failed}
       ),
       do: {detail, done ++ [step], failed}

  defp result(
         %RunEvent{kind: :compensation_failed, payload: %{"step" => step}},
         {detail, done, failed}
       ),
       do: {detail, done, failed ++ [step]}

  defp result(_event, acc), do: acc

  defp pending(run_id), do: detail(run_id)["compensation_pending"]

  defp as_member(run, actor) do
    with %{} = reference <- RecordActor.reference(actor, run.tenant_id),
         snapshot = Map.put(run.scope_snapshot || %{}, "actor", reference),
         {:ok, scope} <- RoleContext.step_scope(%{run | scope_snapshot: snapshot}) do
      {:ok, scope}
    else
      _not_a_member -> {:error, Ash.Error.Forbidden.exception([])}
    end
  end

  # Under the run's lock, so two callers cannot both undo one step: the second
  # waits, then finds the first one's result.
  defp undo(run, scope, step, stage) do
    {:ok, :checked} =
      Events.transact([Run, RunEvent, Stage], fn ->
        {:ok, %Run{}} = locked(run.id)

        if to_string(step.name) in pending(run.id),
          do: Runner.compensate_as(run, scope, step, stage)

        :checked
      end)

    :ok
  end

  defp locked(run_id) do
    Run
    |> Ash.Query.filter(id == ^run_id)
    |> Ash.Query.lock("FOR UPDATE")
    |> Ash.read_one(authorize?: false)
  end
end
