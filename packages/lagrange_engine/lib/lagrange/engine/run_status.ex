defmodule Lagrange.Engine.RunStatus do
  @moduledoc """
  `RunView.state` -> a persisted status atom (`agents/FR-493`).

  Pure: it maps an already-fetched port read to one of seven atoms and never
  calls the port. It reads `RunView.state`, which is authoritative, and never
  folds over `events`.

  The most recent run decides. `:expired` maps to `:failed`: both are
  non-recoverable endings. `:admitted` and `:running` stay distinct, since a
  queued run and a hung one call for opposite actions.

  `:unknown` answers a port error, an unrecognised state, or no runs at all.
  Nothing raises.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Port.RunView

  # The only collapse this vocabulary declares; every other pair of run states
  # must answer differently, so a new collapse is declared here first.
  @equivalent_states [[:expired, :failed]]

  @type status ::
          :queued
          | :in_progress
          | :awaiting_decision
          | :completed
          | :failed
          | :cancelled
          | :unknown

  @doc """
  The groups of run states this mapping deliberately answers alike.

  Every pair of run states outside a group here is required to be
  distinguishable in what `derive/1` returns.
  """
  @spec equivalent_states() :: [[atom()]]
  def equivalent_states, do: @equivalent_states

  @doc """
  Derives the most recent run's persisted status from a port read.

  Accepts what `Lagrange.Engine.Port.AgentRuns.latest_run/2` returns
  (`{:ok, RunView.t() | nil}`) or what `thread_history/2` returns
  (`{:ok, [run_history()]}`, oldest first). An `{:error, term()}` is `:unknown`.
  """
  @spec derive(
          {:ok, [Lagrange.Engine.Port.AgentRuns.run_history()]}
          | {:ok, RunView.t() | nil}
          | {:error, term()}
        ) :: status()
  def derive({:error, _reason}), do: :unknown

  # `nil` is a conversation that has never had a run.
  def derive({:ok, %RunView{state: state}}), do: from_run_state(state)
  def derive({:ok, nil}), do: :unknown

  def derive({:ok, history}) when is_list(history) do
    case List.last(history) do
      nil -> :unknown
      %{run: %RunView{state: state}} -> from_run_state(state)
    end
  end

  defp from_run_state(:admitted), do: :queued
  defp from_run_state(:running), do: :in_progress
  defp from_run_state(:awaiting_input), do: :awaiting_decision
  defp from_run_state(:completed), do: :completed
  defp from_run_state(:failed), do: :failed
  defp from_run_state(:cancelled), do: :cancelled
  defp from_run_state(:expired), do: :failed
  defp from_run_state(_unrecognised), do: :unknown
end
