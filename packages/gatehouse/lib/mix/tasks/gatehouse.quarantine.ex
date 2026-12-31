defmodule Mix.Tasks.Gatehouse.Quarantine do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs quarantined tests and checks their tags"
  @moduledoc """
  Runs each suite's quarantined tests and prints their outcomes; it never
  fails. It first lists the files quarantined for reds on unrelated trees
  (`testing/FR-2080`).

      mix gatehouse.quarantine           # the report-only lane
      mix gatehouse.quarantine --check   # tags are owned and dated; the cap is reported, or fails (`tests: [quarantine_ceiling: :fail]`)
      mix gatehouse.quarantine --check --gate prepush   # a flaky test the push touches fails
  """
  use Mix.Task

  alias Gatehouse.Tests.Quarantine

  @impl Mix.Task
  def run(["--check" | rest]) do
    {failing, reported} = Quarantine.main(Gatehouse.Config.root(), gate: gate(rest))

    for line <- reported, do: Mix.shell().info([:yellow, "  reported:" <> line])

    case failing do
      [] ->
        Mix.shell().info("quarantine: clean")
        Gatehouse.Gates.reported(reported)

      findings ->
        Mix.raise("quarantine:\n" <> Enum.join(findings, "\n"))
    end
  end

  def run([]) do
    Mix.Task.run("compile")
    root = Gatehouse.Config.root()

    for line <- Gatehouse.Tests.UnrelatedReds.lines(Gatehouse.Tests.Store.default(root)),
        do: Mix.shell().info("  " <> line)

    suites = Enum.map(Quarantine.suites(root), &Path.join(root, &1))
    Quarantine.report(suites, [root: root] ++ suite_opts(root))
  end

  def run(_args),
    do: Mix.raise("usage: mix gatehouse.quarantine [--check [--gate precommit|prepush]]")

  defp gate(["--gate", "prepush"]), do: :prepush
  defp gate(["--gate", "precommit"]), do: :precommit
  defp gate([]), do: :precommit

  defp gate(_other),
    do: Mix.raise("usage: mix gatehouse.quarantine --check [--gate precommit|prepush]")

  defp suite_opts(root) do
    case Gatehouse.Tests.Settings.get(root).lanes do
      nil ->
        []

      table ->
        Code.ensure_loaded!(table)

        for {key, fun} <- [args: :compiled, env: :suite_env],
            function_exported?(table, fun, 1),
            do: {key, &apply(table, fun, [Path.relative_to(&1, root)])}
    end
  end
end
