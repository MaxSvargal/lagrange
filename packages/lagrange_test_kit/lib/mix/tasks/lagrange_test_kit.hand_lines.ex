defmodule Mix.Tasks.LagrangeTestKit.HandLines do
  use Boundary, classify_to: LagrangeTestKit

  @shortdoc "Checks or writes the hand-written test lines per resource"
  @moduledoc """
  Counts the hand-written test lines that name each resource of the
  product's domains and the `custom` escapes of each inventory declaration
  (`testing/FR-1263`, `testing/FR-1272`, `LagrangeTestKit.HandLines`) and
  checks them against `hand_lines.ceiling`, failing naming each whose count
  rose above its row. A row whose line ends in `# change: <why>` takes its
  count instead. `--write` lowers rows and adds new ones; it never raises a
  row.

      mix lagrange_test_kit.hand_lines
      mix lagrange_test_kit.hand_lines --write

  `--domains A,B` names the domains (default: every Ash domain of the app),
  `--file` the ceiling (default `hand_lines.ceiling`) and `--tests` the glob
  of test files (default `test/**/*_test.exs`).
  """
  @moduledoc tier: :public

  use Mix.Task

  alias LagrangeTestKit.HandLines

  @doc "Checks the counts against the ceiling, or writes it with `--write`."
  @impl true
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [write: :boolean, domains: :string, file: :string, tests: :string]
      )

    Mix.Task.run("compile")
    resources = Enum.flat_map(domains(opts[:domains]), &Ash.Domain.Info.resources/1)
    tests = Path.wildcard(opts[:tests] || "test/**/*_test.exs")
    lines = HandLines.count(resources, for(path <- tests, do: {path, File.read!(path)}))
    kits = LagrangeTestKit.Kit.all()
    entries = Enum.map(resources, &Mix.Tasks.LagrangeTestKit.Inventory.entry(&1, kits))
    counts = Map.merge(lines, HandLines.escapes(entries))
    file = opts[:file] || "hand_lines.ceiling"
    ceiling = if File.regular?(file), do: File.read!(file), else: ""

    if opts[:write],
      do: write(file, counts, ceiling),
      else: check(file, counts, ceiling)
  end

  defp domains(nil) do
    app = Mix.Project.config()[:app]
    Application.load(app)
    {:ok, modules} = :application.get_key(app, :modules)
    Enum.filter(modules, &Spark.Dsl.is?(&1, Ash.Domain))
  end

  defp domains(names),
    do: names |> String.split(",", trim: true) |> Enum.map(&Module.concat([&1]))

  defp write(file, counts, ceiling) do
    File.write!(file, HandLines.write(counts, ceiling))
    Mix.shell().info("#{file}: #{map_size(counts)} rows")
  end

  defp check(file, counts, ceiling) do
    case HandLines.over(counts, ceiling) do
      [] ->
        raised = HandLines.raised(counts, ceiling)
        if raised != ceiling and ceiling != "", do: File.write!(file, raised)
        Mix.shell().info("#{file}: every declaration within its row")

      over ->
        Mix.raise(
          Enum.map_join(over, "\n", fn {key, count, row} ->
            "#{key}: #{count}, above its row `#{row}` in #{file}; replace hand-written tests " <>
              "with derived examples, or end the row with `# change: <why>`"
          end)
        )
    end
  end
end
