defmodule Lagrange.Engine.Escalation do
  @moduledoc """
  Brings the role a stage `escalates_to` in when a change proves bigger than
  its route expected (`agents/FR-289`): on a route that starts at a role
  measured by size, a plan over the profile's `escalation` bounds, or a
  second send-back by a judging role. On any route, once per run per
  trigger, a failed check whose `escalation/2` answers a trigger brings it
  back (`agents/FR-336`).

  An escalation is recorded in `route_facts["escalations"]`, each entry with
  its trigger in words. An entry marked `"suppressed"` was written before
  the planner's switch was retired and is read as not escalated.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Routes
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts

  @type trigger :: %{String.t() => term()}
  @type verdict :: :proceed | {:escalate, trigger()}

  @doc """
  What the plan on `stage` means for `run`: go on, or bring in the role
  `stage`'s role escalates to. A stage already escalated answers its recorded escalation
  again.
  """
  @spec check(Run.t(), Stage.t()) :: verdict()
  def check(%Run{} = run, %Stage{} = stage) do
    with :size <- Pipelines.capability(run, stage.role, :measured_by),
         %{} = size <- StageProducts.get(stage, :size) do
      measured(run, stage, size)
    else
      _unmeasured -> :proceed
    end
  end

  defp measured(run, stage, size) do
    case recorded(run, stage) do
      %{"suppressed" => false} = trigger ->
        {:escalate, trigger}

      %{} ->
        :proceed

      nil ->
        if handoff_from(stage) in handed_back_by(run),
          do: :proceed,
          else: decide(run, stage, plan_triggers(size, bounds(run)), "plan")
    end
  end

  defp handed_back_by(run) do
    [target(run) | Pipelines.roles_with(run, :judges)]
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&Atom.to_string/1)
  end

  defp target(run) do
    case Enum.find_value(
           Pipelines.roles_with(run, :escalates_to),
           &Pipelines.capability(run, &1, :escalates_to)
         ) do
      {role, _pass} -> role
      nil -> nil
    end
  end

  @doc """
  Where a failed check sends the run by default: the step a repair goes to
  before the repair decides whether the escalation target comes in (`at_send_back/4`).
  """
  @spec at_send_back(Run.t() | nil, Stage.t() | nil) :: {atom(), nil}
  def at_send_back(run, _stage), do: {Pipeline.repairs_to(run || Pipelines.configured()), nil}

  @doc """
  Whether sending `stage` back brings in the role it escalates to: the second
  send-back of a run whose escalation target has not run, or a failed check
  whose `escalation/2` reads a repeat in what it carried.
  """
  @spec at_send_back(Run.t(), Stage.t(), pos_integer(), map()) :: verdict()
  def at_send_back(run, stage, round, carried \\ %{})

  def at_send_back(%Run{} = run, %Stage{} = stage, round, carried) do
    cond do
      Pipelines.capability(run, stage.role, :escalates_to) != nil ->
        repeated(run, stage, carried)

      Pipelines.capability(run, stage.role, :judges) ->
        second_send_back(run, stage, round)

      true ->
        :proceed
    end
  end

  defp repeated(run, stage, carried) do
    run
    |> Pipelines.for_run()
    |> Info.checks()
    |> Enum.find_value(:proceed, &repeat(run, stage, &1, carried))
  end

  defp repeat(run, stage, %{name: name, implementation: check}, carried) do
    key = Atom.to_string(name)

    with true <- Code.ensure_loaded?(check) and function_exported?(check, :escalation, 2),
         %{"at" => at} = trigger <- check.escalation(carried[key], (stage.input || %{})[key]),
         false <- Enum.any?(escalations(run), &(&1["at"] == at)) do
      {:escalate,
       Map.merge(trigger, %{
         "stage_id" => stage.id,
         "suppressed" => false,
         "source" => "escalated",
         "uncounted" => true
       })}
    else
      _no -> nil
    end
  end

  defp second_send_back(run, stage, round) do
    cond do
      round != 2 ->
        :proceed

      recorded(run, stage) ->
        :proceed

      true ->
        decide(run, stage, [%{"kind" => "send_back", "words" => "sent back twice"}], "send_back")
    end
  end

  @doc """
  Records the escalation on the run, once per stage; a failed write is
  logged and the run goes on.
  """
  @spec record(Run.t(), {:escalate, trigger()}, keyword()) :: Run.t()
  def record(%Run{} = run, {:escalate, trigger}, ash) do
    if recorded(run, trigger["stage_id"]) do
      run
    else
      facts = Map.update(run.route_facts || %{}, "escalations", [trigger], &(&1 ++ [trigger]))

      case Engine.record_run_escalation(run, facts, ash) do
        {:ok, run} ->
          run

        {:error, reason} ->
          Logger.warning(
            "agents: run #{run.id} could not record its escalation: #{inspect(reason)}"
          )

          run
      end
    end
  end

  @doc "The trigger in the words the run records: \"11 steps, over 8\"."
  @spec words([trigger()]) :: String.t()
  def words(triggers), do: Enum.map_join(triggers, "; ", & &1["words"])

  defp decide(_run, _stage, [], _at), do: :proceed

  defp decide(run, stage, triggers, at) do
    trigger = %{
      "at" => at,
      "stage_id" => stage.id,
      "triggers" => triggers,
      "words" => words(triggers)
    }

    if target(run) in Routes.not_run(run.route, run.route_facts),
      do: {:escalate, Map.merge(trigger, %{"suppressed" => false, "source" => "escalated"})},
      else: :proceed
  end

  defp plan_triggers(size, bounds) do
    [
      over(size["steps"], bounds["max_steps"], "steps"),
      if(bounds["on_schema_change"] && size["schema_change"],
        do: %{"kind" => "schema_change", "words" => "a schema change"}
      ),
      over(size["files"], bounds["max_files"], "files")
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp over(count, bound, kind) when is_integer(count) and is_integer(bound) and count > bound,
    do: %{
      "kind" => kind,
      "count" => count,
      "bound" => bound,
      "words" => "#{count} #{kind}, over #{bound}"
    }

  defp over(_count, _bound, _kind), do: nil

  @doc """
  The escalation bounds the profile of the role `run` escalates to resolves
  to, over the shipped ones.
  """
  @spec bounds(Run.t()) :: map()
  def bounds(%Run{} = run) do
    subject = run |> target() |> to_string()
    resolved = Profiles.resolve(subject, Loader.context(run, subject))
    Map.merge(Defaults.for(subject).escalation, resolved.profile.escalation || %{})
  end

  defp recorded(run, %Stage{id: id}), do: recorded(run, id)

  defp recorded(%Run{} = run, stage_id) when is_binary(stage_id),
    do: run |> escalations() |> Enum.find(&(&1["stage_id"] == stage_id))

  defp recorded(_run, _stage_id), do: nil

  defp escalations(%Run{route_facts: facts}), do: Map.get(facts || %{}, "escalations", [])

  defp handoff_from(%Stage{input: %{"handoff" => %{"from" => from}}}), do: from
  defp handoff_from(%Stage{}), do: nil
end
