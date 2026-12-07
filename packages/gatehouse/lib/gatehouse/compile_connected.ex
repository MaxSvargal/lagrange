defmodule Gatehouse.CompileConnected do
  @moduledoc """
  The compile-connected edges of each project (`platform/FR-064`), from
  `mix xref graph --label compile-connected`, against the accepted edges in a
  baseline. A project with more edges than its rows is a reported finding
  naming the new ones; the rows only go down, and a row whose edge is gone
  fails.

  The `compile_connected:` section of `.gatehouse.exs`: `baseline:` (the
  `project<TAB>source<TAB>sink` file) and `projects:` (a glob of the project
  directories, each holding a `mix.exs`).
  """

  alias Gatehouse.Config

  @settings [baseline: "compile_connected.tsv", projects: "{apps,packages}/*"]

  @type edge :: {String.t(), String.t()}

  @doc "The `compile_connected:` section of the project at `root`, with its defaults."
  def settings(root \\ Config.root()),
    do: :compile_connected |> Config.section(root) |> Keyword.validate!(@settings)

  @doc "The baseline's path, relative to `root`."
  def baseline(root \\ Config.root()), do: settings(root)[:baseline]

  @doc "Each project directory under `root` with its compile-connected edges, read from the umbrella build."
  @spec measure(Path.t()) :: %{String.t() => [edge()]}
  def measure(root) do
    projects = settings(root)[:projects]

    env = %{
      "MIX_BUILD_PATH" => Path.join(root, "_build/#{Mix.env()}"),
      "MIX_DEPS_PATH" => Path.join(root, "deps")
    }

    previous = Map.new(env, fn {key, _} -> {key, System.get_env(key)} end)
    paths = :code.get_path()
    System.put_env(env)

    try do
      for mix <- Path.wildcard(Path.join([root, projects, "mix.exs"])),
          dir = Path.dirname(mix),
          into: %{} do
        {Path.relative_to(dir, root), dir |> xref() |> parse()}
      end
    after
      :code.set_path(paths)

      Enum.each(previous, fn
        {key, nil} -> System.delete_env(key)
        {key, value} -> System.put_env(key, value)
      end)
    end
  end

  defp xref(dir) do
    app = dir |> Path.basename() |> String.to_atom()

    {:ok, io} = StringIO.open("")
    leader = Process.group_leader()
    Process.group_leader(self(), io)

    try do
      Mix.Project.in_project(app, dir, fn _ ->
        Mix.Task.rerun(
          "xref",
          ~w(graph --label compile-connected --format plain --no-compile --no-deps-check)
        )
      end)
    after
      Process.group_leader(self(), leader)
    end

    {_, output} = StringIO.contents(io)
    output
  end

  @doc """
  The `{source, sink}` file pairs of `mix xref graph --format plain` output,
  between the project's own files: a file compiled from outside the project
  shows as an absolute path and is left out.
  """
  @spec parse(String.t()) :: [edge()]
  def parse(output) do
    {_, edges} =
      output
      |> String.split("\n")
      |> Enum.reduce({nil, []}, fn line, {source, edges} ->
        case Regex.run(~r/^[|`]-- (\S+) \(compile\)$/, line) do
          [_, sink] when source != nil -> {source, [{source, sink} | edges]}
          nil when line != "" and binary_part(line, 0, 1) not in [" ", "|", "`"] -> {line, edges}
          _ -> {source, edges}
        end
      end)

    edges
    |> Enum.reverse()
    |> Enum.reject(fn {source, sink} ->
      Path.type(source) == :absolute or Path.type(sink) == :absolute
    end)
  end

  @doc "The accepted edges of each project in the baseline `text`."
  @spec read(String.t()) :: %{String.t() => [edge()]}
  def read(text) do
    rows =
      for {_n, %{key: key}} <- Gatehouse.Bookkeeping.numbered(:baseline, text),
          [project, source, sink] <- [String.split(key, "\t")],
          do: {project, {source, sink}}

    Enum.group_by(rows, &elem(&1, 0), &elem(&1, 1))
  end

  # A line naming each row of the baseline `text` whose edge `measured` no
  # longer holds (`testing/FR-930`), and `text` without those rows, every
  # other byte kept.
  @doc false
  @spec stale(String.t(), %{String.t() => [edge()]}) :: {[String.t()], String.t()}
  def stale(text, measured) do
    held =
      for {project, edges} <- measured,
          {source, sink} <- edges,
          into: MapSet.new(),
          do: Enum.join([project, source, sink], "\t")

    {rows, kept} = Gatehouse.Bookkeeping.stale(:baseline, text, held)

    lines =
      for %{key: key} <- rows,
          [project, source, sink] <- [String.split(key, "\t")],
          do:
            "#{project} #{source} -> #{sink} is no longer a compile-connected edge; `mix gatehouse.compile_connected --write` drops it"

    {lines, kept}
  end

  @doc "The baseline text holding `edges`."
  @spec render(%{String.t() => [edge()]}) :: String.t()
  def render(edges) do
    rows =
      for {project, pairs} <- Enum.sort(edges),
          {source, sink} <- Enum.sort(pairs),
          do: "#{project}\t#{source}\t#{sink}\n"

    "# Accepted compile-connected edges per project (platform/FR-064); rows only go down.\n" <>
      Enum.join(rows)
  end

  @doc "A finding for each project of `root` with more edges than its baseline rows, naming the new edges."
  @spec findings(Path.t(), %{String.t() => [edge()]}, %{String.t() => [edge()]}) :: [String.t()]
  def findings(root, accepted, measured) do
    for {project, edges} <- Enum.sort(measured),
        allowed = Map.get(accepted, project, []),
        length(edges) > length(allowed) do
      new =
        for {source, sink} <- edges -- allowed,
            do: "#{name(root, project, source)} -> #{name(root, project, sink)}"

      "#{baseline(root)}: #{project} has #{length(edges)} compile-connected edges > #{length(allowed)}: " <>
        Enum.join(new, ", ")
    end
  end

  defp name(root, project, file) do
    with {:ok, text} <- File.read(Path.join([root, project, file])),
         [_, module] <- Regex.run(~r/^\s*defmodule\s+([\w.]+)/m, text) do
      "#{module} (#{file})"
    else
      _ -> file
    end
  end
end
