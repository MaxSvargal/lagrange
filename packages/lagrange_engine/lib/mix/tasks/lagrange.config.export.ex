defmodule Mix.Tasks.Lagrange.Config.Export do
  use Boundary, classify_to: Lagrange.Engine
  @shortdoc "Writes the agent configuration as files"

  @moduledoc """
  Writes every current profile layer under `DIR/profiles/`, one YAML file
  per scope:

      mix lagrange.config.export DIR

  `mix lagrange.config.import` reads the same tree back.
  """
  use Mix.Task

  @requirements ["lagrange.headless", "app.start"]

  @impl Mix.Task
  def run([dir]), do: dir |> Lagrange.Engine.Profiles.Files.export() |> print()

  def run(_args) do
    Mix.shell().error("usage: mix lagrange.config.export DIR")
    exit({:shutdown, 1})
  end

  defp print({:ok, lines}), do: Enum.each(lines, fn line -> Mix.shell().info(line) end)

  defp print({:error, line}) do
    Mix.shell().error(line)
    exit({:shutdown, 1})
  end
end
