defmodule Mix.Tasks.Lagrange.Operators.Create do
  use Boundary, classify_to: Lagrange.Operators
  @shortdoc "Creates an operator and prints its enrollment link"

  @moduledoc """
  Creates an operator in the product's repo (`platform/FR-051`) and prints a
  single-use enrollment link on the admin origin:

      mix lagrange.operators.create owner@example.com

  Takes the email and nothing else; no credential passes through it. A
  release has no Mix, so it runs `Lagrange.Platform.Release.create_operator/1` instead.
  """
  use Mix.Task

  @requirements ["lagrange.headless", "app.start"]

  @impl Mix.Task
  def run([email]),
    do:
      Lagrange.Platform.Release.run_operator(fn -> Lagrange.Operators.Commands.create(email) end)
      |> print()

  def run(_args) do
    Mix.shell().error("usage: mix lagrange.operators.create <email>")
    exit({:shutdown, 1})
  end

  defp print({:ok, line}), do: Mix.shell().info(line)

  defp print({:error, line}) do
    Mix.shell().error(line)
    exit({:shutdown, 1})
  end
end
