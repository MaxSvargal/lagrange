defmodule Gatehouse.PrepushGrant do
  @moduledoc """
  Who may start a prepush or the full suite (`gates/FR-1580`): a caller whose
  `GATEHOUSE_ACTOR` is not `agent`, or an agent whose `GATEHOUSE_PREPUSH_BY`
  names a grant holder, which only the loop's runner and the orchestrator's
  tooling set. `GATEHOUSE_LOOP` grants nothing.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @holders ~w(loop-train loop-verdict orchestrator)
  @refused 77

  @doc "The grant holder of this process's environment, `nil` for an agent without one."
  @spec holder() :: String.t() | nil
  def holder do
    by = Config.env("GATEHOUSE_PREPUSH_BY")

    cond do
      by in @holders -> by
      Gatehouse.Actor.parse(Config.env("GATEHOUSE_ACTOR")) == :agent -> nil
      true -> "person"
    end
  end

  @doc "Exits #{@refused} with the refusal when this process holds no grant to start `what`."
  @spec refuse!(String.t()) :: :ok
  def refuse!(what) do
    if holder() do
      :ok
    else
      Mix.shell().error(message(what))
      exit({:shutdown, @refused})
    end
  end

  @doc "As `refuse!/1` for a command a heavy run would start, when it is a prepush or the full suite."
  @spec refuse_command!([String.t()]) :: :ok
  def refuse_command!(command) do
    if full?(command), do: refuse!(Enum.join(command, " ")), else: :ok
  end

  @doc "The lane gate's `--grant=HOLDER` argument for this process, none without a grant."
  @spec args() :: [String.t()]
  def args do
    case holder() do
      nil -> []
      by -> ["--grant=" <> by]
    end
  end

  defp full?(["mix", "prepush" | _]), do: true
  defp full?(["mix", "gatehouse.run", "prepush" | _]), do: true

  defp full?(["mix", lanes | rest]) when lanes in ["gatehouse.lanes", "test.lanes"],
    do: rest in [[], ["--full"]]

  defp full?(_command), do: false

  defp message(what) do
    "#{what}: refused, exit #{@refused}: GATEHOUSE_ACTOR is agent and GATEHOUSE_PREPUSH_BY names no grant. " <>
      "Lanes and agents never run a prepush or the full suite: run the tests of the files you touched " <>
      "and `mix precommit` once, hand back with prepush=skipped; the train runs the one prepush."
  end
end
