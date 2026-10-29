defmodule Mix.Tasks.Lagrange.Operators.Enable do
  use Boundary, classify_to: Lagrange.Operators
  @shortdoc "Re-enables an operator and prints a new enrollment link"

  @moduledoc """
  Re-enables an operator and prints a new single-use
  enrollment link, which also replaces a lost second factor:

      mix lagrange.operators.enable owner@example.com

  Takes the email and nothing else; no credential passes through it. A
  release has no Mix, so it runs `Lagrange.Platform.Release.enable_operator/1` instead.
  """
  use Mix.Task

  @requirements ["lagrange.headless", "app.start"]

  @impl Mix.Task
  def run([email]),
    do:
      Lagrange.Platform.Release.run_operator(fn -> Lagrange.Operators.Commands.enable(email) end)
      |> print()

  def run(_args) do
    Mix.shell().error("usage: mix lagrange.operators.enable <email>")
    exit({:shutdown, 1})
  end

  defp print({:ok, line}), do: Mix.shell().info(line)

  defp print({:error, line}) do
    Mix.shell().error(line)
    exit({:shutdown, 1})
  end
end
