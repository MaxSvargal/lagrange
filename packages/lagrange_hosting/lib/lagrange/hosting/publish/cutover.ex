defmodule Lagrange.Hosting.Publish.Cutover do
  @moduledoc """
  The end of a publish: shipping a walked deployment (pin, route, cut over)
  or rolling a failed one back (re-pin, unwind only this deployment's
  migration versions).

  ⚠️ This module decides when the route write runs; how is
  `Lagrange.Hosting.Routing.CaddyReconciler`'s: one whole-set request, one route per host.
  """

  alias Lagrange.Hosting.Schema
  alias Lagrange.Hosting.Routing.CaddyReconciler
  alias Lagrange.Hosting.Deployment.Transitions
  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.Publish.Candidate
  alias Lagrange.Hosting.Publish.Phases

  require Logger

  @doc """
  Ships a run whose smoke passed: the slotted cutover, or the in-place pin
  and route move, then `:live`. A switch that could not move traffic answers
  the smoke failing: the previous version was never stopped, so it still
  serves, and the rollback stops the candidate.
  """
  @spec shipped(map()) :: :ok | {:error, {:smoke, String.t()}}
  def shipped(%{slot: slot} = run) when is_binary(slot) do
    case switch_over(run, :passed) do
      :ok ->
        _ = Transitions.transition(run.deployment, run.world, :live)
        :ok

      {:error, reason} ->
        {:error,
         {:smoke,
          "the new version answered, but traffic could not be " <>
            "moved to it: #{Transitions.describe(reason)}"}}
    end
  end

  def shipped(run) do
    pin(run, run.plan.artifact.id)
    _ = Transitions.transition(run.deployment, run.world, :live)
    reconcile(run)
    :ok
  end

  defp pin(run, artifact_ref) do
    Ash.update(run.world.target, %{artifact_ref: artifact_ref},
      action: :pin_artifact,
      actor: run.world.actor
    )
  end

  # ⚠️ Tier 3 only, and explicitly rather than on a timer: only a replacement
  # changes a route, and only once the deployment is live, since the route
  # source withholds an in-place replacement until then.
  #
  # ⚠️ Its absence, its failure and its silence are all tolerated: waiting
  # on it could cost the person's publish.
  #
  # The reconciler only runs where Caddy does, so a staging publish on a
  # developer's machine has none. Every pass repeats the route change, so a
  # router that fails or is slow costs a route that moves one pass later.
  defp reconcile(%{plan: %{tier: :replace}} = run) do
    case CaddyReconciler.confirm() do
      {:unconfirmed, reason} ->
        Logger.warning(
          "deployment #{run.deployment.id}: the route reconcile was not confirmed " <>
            "(#{inspect(reason)}); the next reconcile pass carries it"
        )

      _confirmed_or_no_router ->
        :ok
    end

    :ok
  end

  defp reconcile(_reload_or_restart), do: :ok

  @doc false
  def unproven(run, output) do
    run.deployment
    |> Transitions.fail(run.world, :prove, output)
    |> Transitions.transition(run.world, :failed)

    :ok
  end

  @doc """
  Rolls a failed run back whole: `begin_rollback/3`, then `unwound/1`.
  """
  @spec rolled_back(map(), atom(), String.t()) :: :ok
  def rolled_back(run, phase, output) do
    run
    |> begin_rollback(phase, output)
    |> unwound()
  end

  @doc """
  Starts a failed run's rollback: stops the candidate, attaches the failure,
  moves to `:rolling_back` and pins what the environment served before.
  """
  @spec begin_rollback(map(), atom(), String.t()) :: map()
  def begin_rollback(run, phase, output) do
    deployment =
      run.deployment
      |> Transitions.fail(run.world, phase, output)
      |> Transitions.transition(run.world, :rolling_back)

    restored(%{run | deployment: deployment})
  end

  # The pin goes back to what the environment served before this deployment,
  # nil included: a failed FIRST publish has no previous artifact, and
  # leaving the pin on the artifact that just failed is the one outcome a
  # rollback exists to prevent.
  @doc "Stops the candidate and re-pins the previous artifact. Repeating it changes nothing."
  @spec restored(map()) :: map()
  def restored(run) do
    _ = switch_over(run, :failed)
    pin(run, run.plan.previous && run.plan.previous.id)
    run
  end

  @doc """
  Ends a run that is rolling back: unwinds this deployment's migration
  versions, then `:rolled_back`, or `:failed` at `:rollback` when the unwind
  fails.
  """
  @spec unwound(map()) :: :ok
  def unwound(run) do
    case with(:ok <- unwind(run), do: restore(run)) do
      :ok ->
        _ = Transitions.transition(run.deployment, run.world, :rolled_back)
        restored_route(run)

      {:error, rollback_output} ->
        run.deployment
        |> Transitions.fail(run.world, :rollback, rollback_output)
        |> Transitions.transition(run.world, :failed)

        restored_route(run)
    end
  end

  # ⚠️ After the unwind, so the previous version starts on its own schema.
  defp restore(%{deployment: %{in_place: true}} = run), do: Phases.restore_in_place(run)
  defp restore(_run), do: :ok

  defp restored_route(%{deployment: %{in_place: true}} = run), do: reconcile(run)
  defp restored_route(_run), do: :ok

  # ⚠️ By step, never `--all`, through `Schema.unwind/4`: `before` bounds
  # the unwind to this deployment's additions; `--all` would drop an earlier
  # publish's tables.
  defp unwind(%{record: nil}), do: :ok
  defp unwind(%{before: [], record: %{credential: nil}}), do: :ok

  defp unwind(run) do
    case Map.get(run.record, :credential) do
      nil ->
        :ok

      credential ->
        case Schema.unwind(run.record, credential, run.before, Phases.in_slot(run)) do
          {_applied, {:error, {_step, output}}} -> {:error, output}
          {_applied, _clean} -> :ok
        end
    end
  end

  @doc """
  The steps a deployment takes after its smoke check, in order, for the
  check's outcome.

  The pin comes first, so a crash before the address moves leaves traffic on
  the build the environment records. A failed check touches only the
  candidate: the previous instance is the one serving.
  """
  @spec cutover(:passed | :failed) :: [atom()]
  def cutover(:passed), do: [:pin, :move_serving_address, :stop_previous]
  def cutover(:failed), do: [:stop_candidate]

  @doc """
  Runs `cutover/1`'s steps for `outcome`, stopping at the first that fails.

  A step that fails stops the ones after it, so a switch that did not move
  traffic never stops the version that still serves. A run without a slot
  publishes in place and has nothing to switch.

  Public so the deployment tests can exercise it directly.
  """
  @spec switch_over(map(), :passed | :failed) :: :ok | {:error, term()}
  def switch_over(%{slot: nil}, _outcome), do: :ok

  # The accumulator carries what the router said about the move to
  # `:stop_previous`: it starts `:no_router` only so a step list without a
  # move has a value, and `:move_serving_address` always replaces it before
  # `:stop_previous` reads it.
  def switch_over(run, outcome) do
    cutover(outcome)
    |> Enum.reduce_while({:ok, :no_router}, fn step, {:ok, confirmation} ->
      case cutover_step(run, step, confirmation) do
        {:error, _} = error -> {:halt, error}
        {:ok, _moved, confirmation} -> {:cont, {:ok, confirmation}}
        _done -> {:cont, {:ok, confirmation}}
      end
    end)
    |> case do
      {:ok, _confirmation} -> :ok
      {:error, _} = error -> error
    end
  end

  defp cutover_step(run, :pin, _confirmation), do: pin(run, run.plan.artifact.id)

  defp cutover_step(run, :move_serving_address, _confirmation),
    do: Candidate.switch(run.record, run.world.target_workspace, run.slot, run.address)

  defp cutover_step(run, :stop_previous, confirmation),
    do: Candidate.stop_previous(run.record, run.serving, confirmation)

  defp cutover_step(run, :stop_candidate, _confirmation),
    do: MaterializedApp.stop(run.record, run.slot)
end
