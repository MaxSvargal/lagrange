defmodule Lagrange.Hosting.Deployment.Transitions do
  @moduledoc """
  A deployment row's moves, each written first and broadcast second: the
  phase transitions a publish walks and the failure it ends in.

  A refused move is answered, never walked past. Into a working phase it is
  that phase failing, so the walk rolls back.
  """

  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Publish.Steps

  require Logger

  # Written first, broadcast second, every time. A broadcast that preceded
  # the write is a monitor re-reading a row that still holds the state before
  # the one it was told about.
  #
  # A refused move is answered, never walked past. Into a working phase it is
  # that phase failing, `{:error, {phase, output}}`, so the walk rolls back.
  # Into `:rolling_back` or a terminal state it ends the deployment
  # `:failed`, which every in-flight state accepts.
  @doc false
  def transition(deployment, world, state) do
    case {advance(deployment, world, state), List.keyfind(Steps.phases(), state, 0)} do
      {{:ok, updated}, nil} -> updated
      {{:ok, updated}, _working} -> {:ok, updated}
      {{:error, output}, {^state, name, _work}} -> {:error, {name, output}}
      {{:error, output}, nil} -> ended_failed(deployment, world, output)
    end
  end

  defp advance(deployment, world, state) do
    case Ash.update(deployment, %{to: state}, action: :advance, actor: world.actor) do
      {:ok, updated} ->
        :ok =
          Lagrange.Hosting.announce_deployment(
            world.tenant_id,
            updated.id,
            updated.state,
            world.project_id
          )

        {:ok, updated}

      {:error, reason} ->
        Logger.error("deployment #{deployment.id} could not move to #{state}: #{inspect(reason)}")

        {:error,
         "the move from #{deployment.state} to #{state} was refused: " <>
           if(is_exception(reason), do: Exception.message(reason), else: inspect(reason))}
    end
  end

  # A row already ended has nothing left to end, and a second failure would
  # overwrite the one it ended with.
  defp ended_failed(deployment, world, output) do
    if deployment.state in Deployment.in_flight_states(),
      do: end_failed(deployment, world, output),
      else: deployment
  end

  defp end_failed(deployment, world, output) do
    output =
      if deployment.failure_output,
        do: output <> "\n\nEarlier failure:\n" <> deployment.failure_output,
        else: output

    deployment
    |> fail(world, failed_phase(deployment.state), output)
    |> advance(world, :failed)
    |> case do
      {:ok, ended} -> ended
      {:error, _refused} -> deployment
    end
  end

  defp failed_phase(:admitted), do: :admit
  defp failed_phase(:rolling_back), do: :rollback
  defp failed_phase(:awaiting_capacity), do: :build

  defp failed_phase(state) do
    {^state, name, _work} = List.keyfind(Steps.phases(), state, 0)
    name
  end

  @doc false
  def fail(deployment, world, phase, output) do
    case Ash.update(deployment, %{failure_phase: phase, failure_output: output},
           action: :attach_failure,
           actor: world.actor
         ) do
      {:ok, updated} -> updated
      {:error, _reason} -> deployment
    end
  end

  @doc false
  def describe({step, message}) when is_atom(step) and is_binary(message),
    do: "#{step}: #{message}"

  def describe(message) when is_binary(message), do: message
  def describe(other), do: inspect(other)
end
