defmodule Mix.Tasks.Lagrange.Op do
  use Boundary, classify_to: Lagrange.Platform.Release
  @shortdoc "Runs an operator command an extension declares"

  @moduledoc """
  Runs the operator command `NAME` a registered extension declares in its
  `operator_commands/0` with `ARGS`, and prints its result (`platform/FR-225`):

      mix lagrange.op operators.create owner@example.com

  An unknown name lists the declared commands and exits non-zero. A release
  runs `Lagrange.Platform.Release.op/2` instead.
  """
  use Mix.Task

  @requirements ["lagrange.headless", "app.start"]

  @impl Mix.Task
  def run([name | args]) do
    case Lagrange.Platform.Release.operator(name) do
      {:ok, {module, function}} ->
        fn -> apply(module, function, args) end
        |> Lagrange.Platform.Release.run_operator()
        |> print()

      :error ->
        print({:error, Lagrange.Platform.Release.unknown_operator(name)})
    end
  end

  def run([]), do: print({:error, Lagrange.Platform.Release.unknown_operator("")})

  defp print({:ok, line}), do: Mix.shell().info(line)

  defp print({:error, line}) do
    Mix.shell().error(line)
    exit({:shutdown, 1})
  end
end
