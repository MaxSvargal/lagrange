defmodule Mix.Tasks.Lagrange.Operators.Disable do
  use Boundary, classify_to: Lagrange.Operators
  @shortdoc "Disables an operator and signs it out everywhere"

  @moduledoc """
  Disables an operator: revokes every token it holds
  and closes its live admin sockets:

      mix lagrange.operators.disable owner@example.com

  Takes the email and nothing else; no credential passes through it. A
  release has no Mix, so it runs `Lagrange.Platform.Release.disable_operator/1` instead.
  """
  use Mix.Task

  @requirements ["lagrange.headless", "app.start"]

  @impl Mix.Task
  def run([email]),
    do:
      Lagrange.Platform.Release.run_operator(fn -> Lagrange.Operators.Commands.disable(email) end)
      |> print()

  def run(_args) do
    Mix.shell().error("usage: mix lagrange.operators.disable <email>")
    exit({:shutdown, 1})
  end

  defp print({:ok, line}), do: Mix.shell().info(line)

  defp print({:error, line}) do
    Mix.shell().error(line)
    exit({:shutdown, 1})
  end
end
