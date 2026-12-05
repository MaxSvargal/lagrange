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

  `--domains A,B` (or `--domain A` once per domain) names the domains
  (default: every Ash domain of the app), `--file` or `--ceiling` the ceiling
  (default `hand_lines.ceiling`) and `--tests` the glob of test files, or a
  directory whose `.ex` and `.exs` files count, once per glob or directory
  (default `test/**/*_test.exs`). Each resource and `(none)` has a row, `0`
  where no file counts toward it.
  """
  @moduledoc tier: :public

  use Mix.Task

  alias LagrangeTestKit.HandLines

  @doc "Checks the counts against the ceiling, or writes it with `--write`."
  @impl true
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [
          write: :boolean,
          domains: :string,
          domain: :keep,
          file: :string,
          ceiling: :string,
          tests: :keep
        ]
      )

    Mix.Task.run("compile")
    resources = Enum.flat_map(domains(opts), &Ash.Domain.Info.resources/1)
    tests = Enum.flat_map(test_globs(opts), &Path.wildcard/1)
    zeros = Map.new(["(none)" | Enum.map(resources, &inspect/1)], &{&1, 0})
    lines = HandLines.count(resources, for(path <- tests, do: {path, File.read!(path)}))
    kits = LagrangeTestKit.Kit.all()
    entries = Enum.map(resources, &Mix.Tasks.LagrangeTestKit.Inventory.entry(&1, kits))
    counts = zeros |> Map.merge(lines) |> Map.merge(HandLines.escapes(entries))
    file = opts[:file] || opts[:ceiling] || "hand_lines.ceiling"
    ceiling = if File.regular?(file), do: File.read!(file), else: ""

    if opts[:write],
      do: write(file, counts, ceiling),
      else: check(file, counts, ceiling)

    :ok
  end

  defp domains(opts) do
    case {opts[:domains], Keyword.get_values(opts, :domain)} do
      {nil, []} ->
        app = Mix.Project.config()[:app]
        Application.load(app)
        {:ok, modules} = :application.get_key(app, :modules)
        Enum.filter(modules, &Spark.Dsl.is?(&1, Ash.Domain))

      {names, named} ->
        (String.split(names || "", ",", trim: true) ++ named)
        |> Enum.map(&Module.concat([&1]))
    end
  end

  defp test_globs(opts) do
    case Keyword.get_values(opts, :tests) do
      [] ->
        ["test/**/*_test.exs"]

      given ->
        for glob <- given,
            do: if(File.dir?(glob), do: Path.join(glob, "**/*.{ex,exs}"), else: glob)
    end
  end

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
            [_key, limit | _rest] = String.split(row)

            "#{key} #{count}: above the row #{limit} (`#{row}` in #{file}); replace hand-written tests " <>
              "with derived examples, or end the row with `# change: <why>`"
          end)
        )
    end
  end
end
