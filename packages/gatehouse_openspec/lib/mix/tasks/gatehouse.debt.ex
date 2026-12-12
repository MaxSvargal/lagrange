defmodule Mix.Tasks.Gatehouse.Debt do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints the debt ledger, its budget and trend, or the due debt"
  @moduledoc """
  Prints the debt ledger (`testing/FR-1439`, `FR-1441`): the entries by
  origin with their cost per metric, the count against
  `openspec: [debt: [budget:]]`, the expired entries and the count now, 7
  and 28 days ago, and appends the day's `debt_total` event once. `due`
  lists the due entries; `--write` writes them as the draft change
  `pay-the-debt-due-<date>`. `--json` prints the report as JSON and
  appends nothing. Exits 0 whatever the ledger holds.

      mix gatehouse.debt
      mix gatehouse.debt --json
      mix gatehouse.debt due
      mix gatehouse.debt due --write
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Debt.{Due, Report}

  @impl Mix.Task
  def run(argv) do
    {opts, args} = OptionParser.parse!(argv, strict: [write: :boolean, json: :boolean])
    root = Gatehouse.Config.root()
    report = Report.build(root, Date.utc_today())

    case {args, opts[:json] == true} do
      {[], true} ->
        Mix.shell().info(JSON.encode!(Report.json(report)))

      {[], false} ->
        Mix.shell().info(Report.text(report))

        with {:error, line} <- Report.record(root, report), do: Mix.shell().error(line)

      {["due"], _} ->
        due(root, report, opts[:write] == true)

      _ ->
        Mix.shell().error("usage: mix gatehouse.debt [due [--write]] [--json]")
    end
  end

  defp due(root, report, write?) do
    due = Due.list(report)

    Mix.shell().info(
      "Due debt: #{length(due)} entries\n" <>
        Enum.map_join(due, "", &("  " <> Report.line(&1) <> "\n"))
    )

    case write? && Due.write(root, due, report.today) do
      dir when is_binary(dir) -> Mix.shell().info("wrote #{Path.relative_to(dir, root)}")
      _ -> :ok
    end
  end
end
