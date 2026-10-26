defmodule Gatehouse.BoundaryOptOuts do
  @moduledoc """
  The modules that opt out of the boundary checker, counted per app against
  a baseline (`verification/FR-057`). An opt-out is a `use Boundary` whose
  `check:` sets `in: false` or `out: false`.

  The `boundary:` section of `.gatehouse.exs`: `baseline:` (the file of
  `app<TAB>count` rows) and `apps:` (a glob of the app directories, `.` for
  a single project), and `uses:` (the modules whose `use` carries the
  boundary options, `["Boundary"]` unless a macro wraps it). An app is its
  directory's name.
  """

  alias Gatehouse.Config

  @settings [
    baseline: "boundary_opt_outs.tsv",
    apps: ".",
    uses: ["Boundary"],
    exemptions: "boundary_exemptions.tsv",
    roots: "{apps,packages}/*"
  ]
  @header """
  # Modules per app whose `use Boundary` sets `check: [in: false` or
  # `out: false` (verification/FR-057). A row only falls.
  """
  @opt_out ~r/\bcheck:\s*\[[^\]]*\b(?:in|out):\s*false/
  @defmodule ~r/^\s*defmodule\s+([\w.]+)\s+do\b/m
  @heredoc ~r/("""|''')[ \t]*\n(.*?)\n[ \t]*\1/s
  @sources ~w(lib dev test/support test/promoted/*/support)

  @type opt_out :: {app :: String.t(), module :: String.t(), file :: String.t()}

  @doc "The `boundary:` section of the project at `root`, with its defaults."
  def settings(root \\ Config.root()),
    do: :boundary |> Config.section(root) |> Keyword.validate!(@settings)

  @doc "The baseline's path, relative to `root`."
  def baseline_path(root \\ Config.root()), do: settings(root)[:baseline]

  @doc "The app directories under `root`, relative to it."
  def app_dirs(root \\ Config.root()) do
    case settings(root)[:apps] do
      "." ->
        ["."]

      glob ->
        root
        |> Path.join(glob <> "/mix.exs")
        |> Path.wildcard()
        |> Enum.map(&(&1 |> Path.dirname() |> Path.relative_to(root)))
        |> Enum.sort()
    end
  end

  @doc "Every opt-out under an app's `lib`, `dev`, `test/support` and `test/promoted/*/support` in the tree at `root`."
  @spec measure(String.t()) :: [opt_out()]
  def measure(root) do
    uses = settings(root)[:uses]

    root
    |> app_dirs()
    |> Enum.flat_map(fn app ->
      for source <- @sources,
          file <- root |> Path.join(app) |> Path.join(source <> "/**/*.ex") |> Path.wildcard(),
          do: file
    end)
    |> Enum.sort()
    |> Task.async_stream(&scan(Path.relative_to(&1, root), File.read!(&1), uses),
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, opt_outs} -> opt_outs end)
  end

  @doc "Every opt-out under an app's `lib`, `dev`, `test/support` and `test/promoted/*/support` in the commit `ref` of the repository at `root`."
  @spec measure_at(String.t(), String.t()) :: [opt_out()]
  def measure_at(root, ref) do
    sources =
      Enum.map(@sources, &Gatehouse.Glob.to_regex(source_glob(settings(root)[:apps], &1)))

    uses = settings(root)[:uses]
    patterns = Enum.flat_map(uses, &["-e", "use " <> &1])

    case System.cmd("git", ["grep", "-l"] ++ patterns ++ [ref, "--"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.map(&String.replace_prefix(&1, ref <> ":", ""))
        |> Enum.filter(fn path -> Enum.any?(sources, &Regex.match?(&1, path)) end)
        |> Enum.flat_map(fn path ->
          {text, 0} = System.cmd("git", ["show", "#{ref}:#{path}"], cd: root)
          scan(path, text, uses)
        end)

      _none ->
        []
    end
  end

  defp source_glob(".", source), do: source <> "/**/*.ex"
  defp source_glob(apps, source), do: apps <> "/" <> source <> "/**/*.ex"

  @doc """
  The opt-outs one source file declares, at `path` under an app's source
  directory; `uses` defaults to the project's `boundary: [uses:]`.
  """
  @spec scan(String.t(), String.t(), [String.t()]) :: [opt_out()]
  def scan(path, text, uses \\ settings()[:uses]) do
    app =
      path |> Path.split() |> Enum.take_while(&(&1 not in ["lib", "dev", "test"])) |> List.last() ||
        "."

    text
    |> declarations(uses)
    |> Enum.filter(fn {_offset, declaration} -> Regex.match?(@opt_out, declaration) end)
    |> Enum.map(fn {offset, _declaration} -> {app, module_at(text, offset), path} end)
  end

  defp declarations(text, uses) do
    use =
      Regex.compile!(
        "^[ \\t]*\\Kuse (?:" <> Enum.map_join(uses, "|", &Regex.escape/1) <> ")\\b",
        "m"
      )

    for [{offset, _length}] <- Regex.scan(use, text, return: :index) do
      rest = binary_part(text, offset, byte_size(text) - offset)
      [first | more] = String.split(rest, "\n")
      continued = Enum.take_while(more, &Regex.match?(~r/\A\s{4,}\S/, &1))
      {offset, Enum.join([first | continued], "\n")}
    end
  end

  defp module_at(text, offset) do
    text
    |> binary_part(0, offset)
    |> blank_heredocs()
    |> then(&Regex.scan(@defmodule, &1))
    |> List.last()
    |> case do
      [_, module] -> module
      nil -> "(no module)"
    end
  end

  defp blank_heredocs(text) do
    Regex.replace(@heredoc, text, fn _all, delimiter, body ->
      delimiter <> "\n" <> String.replace(body, ~r/\S/, " ") <> "\n" <> delimiter
    end)
  end

  @doc "Opt-outs per app, every app at `root` included at zero."
  @spec counts(String.t(), [opt_out()]) :: %{String.t() => non_neg_integer()}
  def counts(root, opt_outs) do
    apps = root |> app_dirs() |> Map.new(&{Path.basename(&1), 0})

    Enum.reduce(opt_outs, apps, fn {app, _module, _file}, acc ->
      Map.update(acc, app, 1, &(&1 + 1))
    end)
  end

  @doc "The baseline's rows, `app => count`."
  @spec read(String.t()) :: %{String.t() => non_neg_integer()}
  def read(text) do
    for line <- String.split(text, "\n"),
        line = String.trim(line),
        line != "" and not String.starts_with?(line, "#"),
        [app, count | _] = String.split(line, "\t"),
        into: %{},
        do: {app, String.to_integer(String.trim(count))}
  end

  @doc "The baseline file for `rows`."
  @spec render(%{String.t() => non_neg_integer()}) :: String.t()
  def render(rows) do
    @header <> Enum.map_join(Enum.sort(rows), "", fn {app, count} -> "#{app}\t#{count}\n" end)
  end

  @doc """
  `baseline` lowered to `counts` wherever the count is lower: no row rises,
  and an app with no row gets none.
  """
  @spec lowered(map(), map()) :: map()
  def lowered(baseline, counts) do
    Map.new(baseline, fn {app, row} -> {app, min(row, Map.get(counts, app, 0))} end)
  end

  @doc """
  `{:ok, report}` when no app counts more opt-outs than its row, else
  `{:error, report}` naming each app over its row, the row, and each of its
  opt-out modules `previous` (the last committed opt-outs) does not hold.
  """
  @spec verdict(map(), [opt_out()], [opt_out()], map(), String.t()) :: {:ok | :error, String.t()}
  def verdict(baseline, opt_outs, previous, counts, path \\ "the baseline") do
    known = MapSet.new(previous, fn {app, module, _file} -> {app, module} end)

    over =
      for {app, count} <- Enum.sort(counts), count > Map.get(baseline, app, 0) do
        fresh =
          for {^app, module, file} <- opt_outs,
              not MapSet.member?(known, {app, module}),
              do: "    #{module}  #{file}\n"

        "  #{path}\t#{app}\t#{Map.get(baseline, app, 0)}: #{count} opt-outs\n" <>
          Enum.join(fresh)
      end

    case over do
      [] ->
        {:ok, "boundary opt-outs: #{length(opt_outs)}, none over #{path}"}

      lines ->
        {:error,
         "boundary opt-outs over their row (verification/FR-057):\n" <>
           Enum.join(lines) <>
           "declare the module's deps and exports instead of `check: [in: false` / `out: false`"}
    end
  end

  @doc """
  Lists each opt-out under `root` and reports an app over its row, naming
  the opt-outs `HEAD` does not hold; `--write` lowers rows and never raises
  one. A report never fails.
  """
  def main(argv, root \\ Config.root()) do
    relative = baseline_path(root)
    path = Path.join(root, relative)
    opt_outs = measure(root)
    counts = counts(root, opt_outs)

    baseline =
      case File.read(path) do
        {:ok, text} -> read(text)
        {:error, _} -> %{}
      end

    for {_app, module, file} <- opt_outs, do: IO.puts("#{file}  #{module}")

    if "--write" in argv do
      File.write!(path, render(lowered(baseline, counts)))
      IO.puts("wrote #{relative}, lowered")
    else
      case verdict(baseline, opt_outs, measure_at(root, "HEAD"), counts, relative) do
        {:ok, report} -> IO.puts(report)
        {:error, report} -> IO.puts("reported: " <> report)
      end
    end
  end
end
