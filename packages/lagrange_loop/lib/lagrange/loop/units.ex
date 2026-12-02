defmodule Lagrange.Loop.Units do
  @moduledoc """
  The transient user units of the loop's runs and answers
  (`coding-loop/FR-662`): the outcome codes other than 0 that end a run by
  design are a success to the service manager.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Runner

  @by_design [:converged, :waiting, :stalled, :refused]

  defp by_design, do: Enum.map(@by_design, &Runner.exit_code/1)

  @doc "The unit property that takes the outcome codes other than 0 as a success."
  @spec success_property() :: String.t()
  def success_property,
    do: "SuccessExitStatus=" <> Enum.map_join(by_design() -- [0], " ", &to_string/1)
end
