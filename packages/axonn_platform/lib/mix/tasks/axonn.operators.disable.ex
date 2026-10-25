defmodule Mix.Tasks.Axonn.Operators.Disable do
  use Boundary, classify_to: Axonn.Operators
  @shortdoc "Disables an operator and signs it out everywhere"

  @moduledoc """
  Disables an operator: revokes every token it holds
  and closes its live admin sockets:

      mix axonn.operators.disable owner@example.com

  Takes the email and nothing else; no credential passes through it. A
  release has no Mix, so it runs `Axonn.Platform.Release.disable_operator/1` instead.
  """
  use Mix.Task

  @requirements ["axonn.headless", "app.start"]

  @impl Mix.Task
  def run([email]),
    do: Axonn.Platform.Release.run_operator(fn -> Axonn.Operators.Commands.disable(email) end) |> print()

  def run(_args) do
    Mix.shell().error("usage: mix axonn.operators.disable <email>")
    exit({:shutdown, 1})
  end

  defp print({:ok, line}), do: Mix.shell().info(line)

  defp print({:error, line}) do
    Mix.shell().error(line)
    exit({:shutdown, 1})
  end
end
