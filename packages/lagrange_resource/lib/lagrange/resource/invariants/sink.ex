defmodule Lagrange.Resource.Invariants.Sink do
  @moduledoc """
  Where a reported broken row goes (`platform/FR-128`), named by
  `config :lagrange_resource, Lagrange.Resource.Invariants, sink:`. It is
  called after the action's transaction; one that raises is logged, and the
  action keeps its result.
  """
  @moduledoc tier: :extension

  alias Lagrange.Resource.Invariants.Issue

  require Logger

  @callback report(Issue.t()) :: any()

  @doc "The configured sink, or nil."
  @spec configured() :: module() | nil
  def configured,
    do:
      Keyword.get(
        Lagrange.Config.get_env(:lagrange_resource, Lagrange.Resource.Invariants, []),
        :sink
      )

  @doc "Hands `issue` to the configured sink."
  @spec hand(Issue.t()) :: :ok
  def hand(%Issue{} = issue) do
    case configured() do
      nil -> Logger.error("no invariant sink is configured: #{issue.invariant} is broken")
      sink -> sink.report(issue)
    end

    :ok
  rescue
    error ->
      Logger.error("invariant sink failed: " <> Exception.message(error))
      :ok
  catch
    kind, reason ->
      Logger.error("invariant sink failed: #{inspect({kind, reason})}")
      :ok
  end
end
