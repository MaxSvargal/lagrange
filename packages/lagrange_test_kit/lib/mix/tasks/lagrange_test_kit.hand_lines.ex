defmodule Mix.Tasks.LagrangeTestKit.HandLines do
  use Boundary, classify_to: LagrangeTestKit

  @shortdoc "Checks or writes the hand-written test lines per resource"
  @moduledoc """
  Counts the hand-written test lines that name each resource of the
  product's domains (`testing/FR-1263`, `LagrangeTestKit.HandLines`) and
  checks them against `hand_lines.ceiling`, failing naming each resource
  whose count rose above its row. `--write` lowers rows and adds new ones;
  it never raises a row.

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
    counts = HandLines.count(resources, for(path <- tests, do: {path, File.read!(path)}))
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
        Mix.shell().info("#{file}: every resource within its row")

      over ->
        Mix.raise(
          Enum.map_join(over, "\n", fn {key, count, row} ->
            "#{key}: #{count} hand-written test lines, above its row `#{row}` in #{file}; " <>
              "replace them with derived examples, or raise the row with `# change: <id>`"
          end)
        )
    end
  end
end
