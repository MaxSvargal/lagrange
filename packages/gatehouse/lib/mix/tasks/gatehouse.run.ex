defmodule Mix.Tasks.Gatehouse.Run do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs a gate's steps"
  @moduledoc """
  Runs the steps of the gate `.gatehouse.exs` names under `gates:`.

      mix gatehouse.run precommit   # the steps the diff reaches
      mix gatehouse.run precommit --all   # every step, whatever the diff
      mix gatehouse.run prepush     # every step, skipping those passed since the last green run

  It prints a summary and raises naming each failed or skipped step.
  """
  use Mix.Task

  @impl Mix.Task
  def run([gate]), do: Gatehouse.Gates.main(String.to_atom(gate))

  def run([gate, "--all"]),
    do: Gatehouse.Gates.main(String.to_atom(gate), Gatehouse.Config.read(), all: true)

  def run(_args), do: Mix.raise("usage: mix gatehouse.run GATE [--all]")
end
