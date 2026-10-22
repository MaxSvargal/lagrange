defmodule Mix.Tasks.Gatehouse.Quarantine do
  @shortdoc "Runs quarantined tests and checks their tags"
  @moduledoc """
  Runs each suite's quarantined tests and prints their outcomes; it never
  fails.

      mix gatehouse.quarantine           # the report-only lane
      mix gatehouse.quarantine --check   # tags are owned and dated; the cap is reported
  """
  use Mix.Task

  alias Gatehouse.Tests.Quarantine

  @impl Mix.Task
  def run(["--check"]) do
    {failing, reported} = Quarantine.main(Gatehouse.Config.root())

    for line <- reported, do: Mix.shell().info([:yellow, "  reported:" <> line])

    case failing do
      [] -> Mix.shell().info("quarantine: clean")
      findings -> Mix.raise("quarantine:\n" <> Enum.join(findings, "\n"))
    end
  end

  def run([]) do
    Mix.Task.run("compile")
    root = Gatehouse.Config.root()
    Quarantine.report(Enum.map(Quarantine.suites(root), &Path.join(root, &1)))
  end

  def run(_args), do: Mix.raise("usage: mix gatehouse.quarantine [--check]")
end
