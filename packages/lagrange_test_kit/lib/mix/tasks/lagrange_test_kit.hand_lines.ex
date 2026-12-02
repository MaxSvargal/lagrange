defmodule Mix.Tasks.LagrangeTestKit.HandLines do
  use Boundary, classify_to: LagrangeTestKit

  @shortdoc "Counts hand-written test lines per resource against hand_lines.ceiling"

  @moduledoc """
  The lines of the hand-written test files that name each resource of the
  project's `ash_domains`, held to the rows of a keyed `hand_lines.ceiling`
  (`testing/FR-1263`). A file names a resource when it mentions its module,
  its last segment in backticks, or one of its code interface functions on
  the module that defines it. A file naming several resources counts for
  each; a file naming none counts for `(none)`; a file that `use`s a
  derived suite (`Lagrange.Examples.*`) counts for none.

      mix lagrange_test_kit.hand_lines [--domain MyApp.Billing ...]
        [--tests test ...] [--ceiling hand_lines.ceiling] [--write]

  With the ceiling present, a count above its row, or a resource with no
  row, fails. `--write` lowers rows, adds rows for new resources and drops
  rows of resources that are gone; it never raises a row.
  """
  use Mix.Task

  @requirements ["app.config"]

  @none "(none)"
  @derived ~r/^\s*use\s+Lagrange\.Examples\./m

  @impl Mix.Task
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [domain: :keep, tests: :keep, ceiling: :string, write: :boolean]
      )

    apps = Mix.Project.apps_paths() || %{Mix.Project.config()[:app] => "."}
    ceiling = opts[:ceiling] || "hand_lines.ceiling"

    resources =
      opts
      |> Keyword.get_values(:domain)
      |> Enum.map(&Module.concat([&1]))
      |> domains(apps)
      |> Enum.flat_map(&needles/1)

    counts = count(files(Keyword.get_values(opts, :tests), apps), resources)
    rows = read(ceiling)

    cond do
      opts[:write] ->
        File.write!(ceiling, render(lowered(rows, counts)))
        Mix.shell().info("hand_lines: wrote #{map_size(counts)} rows to #{ceiling}")

      rows == nil ->
        Mix.shell().info("hand_lines: no #{ceiling}; counts:\n" <> table(counts))

      true ->
        check!(counts, rows, ceiling)
    end

    :ok
  end

  defp domains([], apps) do
    apps
    |> Map.keys()
    |> Enum.sort()
    |> Enum.flat_map(fn app ->
      _loaded = Application.load(app)
      LagrangeTestKit.Config.get_env(app, :ash_domains, [])
    end)
    |> Enum.uniq()
  end

  defp domains(named, _apps), do: named

  defp needles(domain) do
    for reference <- Ash.Domain.Info.resource_references(domain) do
      resource = reference.resource
      name = inspect(resource)
      last = resource |> Module.split() |> List.last()

      functions =
        for {module, interface} <-
              Enum.map(reference.definitions, &{domain, &1}) ++
                Enum.map(Ash.Resource.Info.interfaces(resource), &{resource, &1}),
            match?(%Ash.Resource.Interface{}, interface),
            alias <- [inspect(module), module |> Module.split() |> List.last()],
            uniq: true,
            do: "#{alias}.#{interface.name}"

      {name, [name, "`#{last}`" | functions]}
    end
  end

  defp files([], apps) do
    apps
    |> Map.values()
    |> Enum.flat_map(&Path.wildcard(Path.join(&1, "test/**/*.{ex,exs}")))
  end

  defp files(dirs, _apps), do: Enum.flat_map(dirs, &Path.wildcard(Path.join(&1, "**/*.{ex,exs}")))

  defp count(files, resources) do
    zero = Map.new([{@none, 0} | Enum.map(resources, &{elem(&1, 0), 0})])
    patterns = Enum.map(resources, fn {key, needles} -> {key, pattern(needles)} end)

    files
    |> Enum.map(&File.read!/1)
    |> Enum.reject(&Regex.match?(@derived, &1))
    |> Enum.reduce(zero, fn source, acc ->
      lines = lines(source)

      case for({key, pattern} <- patterns, Regex.match?(pattern, source), do: key) do
        [] -> Map.update!(acc, @none, &(&1 + lines))
        keys -> Enum.reduce(keys, acc, &Map.update!(&2, &1, fn n -> n + lines end))
      end
    end)
  end

  defp pattern(needles) do
    alternatives = Enum.map_join(needles, "|", &Regex.escape/1)
    Regex.compile!("(?<![A-Za-z0-9_.])(?:#{alternatives})(?![A-Za-z0-9_])")
  end

  defp lines(""), do: 0
  defp lines(source), do: source |> String.trim_trailing("\n") |> String.split("\n") |> length()

  defp read(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            line = String.trim(line),
            line != "" and not String.starts_with?(line, "#"),
            [key, value | _] = String.split(line),
            into: %{},
            do: {key, {String.to_integer(value), line}}

      {:error, :enoent} ->
        nil
    end
  end

  defp lowered(rows, counts) do
    Map.new(counts, fn {key, count} ->
      case (rows || %{})[key] do
        {row, line} when row <= count -> {key, line}
        _lower_or_new -> {key, "#{key} #{count}"}
      end
    end)
  end

  defp render(lines) do
    "# Hand-written test lines per resource (testing/FR-1263); only falls.\n" <>
      (lines |> Enum.sort() |> Enum.map_join("", fn {_key, line} -> line <> "\n" end))
  end

  defp check!(counts, rows, ceiling) do
    over =
      for {key, count} <- Enum.sort(counts),
          problem = problem(key, count, rows[key]),
          do: "  #{key} #{count}: #{problem}"

    if over != [] do
      Mix.raise(
        "hand_lines: hand-written test lines rose above #{ceiling}:\n" <>
          Enum.join(over, "\n") <>
          "\nFix: let a derived suite cover the case and delete the hand-written test, " <>
          "or raise the row with a `# change: <id>` tail naming the change that decided it"
      )
    end

    Mix.shell().info("hand_lines: within #{ceiling}:\n" <> table(counts))
  end

  defp problem(_key, 0, nil), do: nil
  defp problem(_key, _count, nil), do: "no row; run with --write"
  defp problem(_key, count, {row, _line}) when count > row, do: "above the row #{row}"
  defp problem(_key, _count, _row), do: nil

  defp table(counts),
    do: counts |> Enum.sort() |> Enum.map_join("\n", fn {key, n} -> "  #{key} #{n}" end)
end
