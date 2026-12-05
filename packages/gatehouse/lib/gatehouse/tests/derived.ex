defmodule Gatehouse.Tests.Derived do
  @moduledoc """
  The derived tests a diff reruns (`testing/FR-1271`). A test a kit derives
  carries `derived:`, its declaration's module name, so a suite of many
  declarations runs only those the diff touched: `narrow/2` answers the
  declarations it did not, and the test run excludes their tests. A
  declaration is a module an Ash domain's file names. It is touched when a
  changed file is in its file's closure, or in a kit's: a file of a
  project's `test_kit/` that holds a `LagrangeTestKit.Kit`. A declaration's
  own `domain:` option is no edge to the domain's other declarations. A
  change of a test, a test support file, a global or a deleted file skips
  nothing.
  """
  @moduledoc tier: :internal

  alias Gatehouse.RawFile
  alias Gatehouse.Tests.Closure, as: TestClosure
  alias Gatehouse.Tests.Settings

  @domain ~r/^\s*use (?:Ash|Lagrange)\.Domain\b/m
  @kit ~r/^\s*@behaviour LagrangeTestKit\.Kit\b/m
  # The options of a `use` run on while a line ends in a comma.
  @suite ~r/^\s*use\s+(?!Ash\.)[A-Z][\w.]*\s*,[ \t]*\n?(?:[^\n]*,[ \t]*\n)*[^\n]*\bdomains?:/m

  @doc """
  What `changed` touches of `graph`'s declarations: `skip`, the ones it does
  not, and `suites`, the test files that derive tests of a domain when a
  kit's source changed. A suite names no kit, so no edge leads to one.
  """
  @spec narrow(TestClosure.Graph.t(), [Path.t()]) :: %{skip: [String.t()], suites: [Path.t()]}
  def narrow(graph, changed) do
    bounds = bounds(graph)

    cond do
      bounds.declarations == [] ->
        %{skip: [], suites: []}

      kit?(graph, changed, bounds) ->
        %{skip: [], suites: Enum.filter(graph.tests, &(read(graph, &1) =~ @suite))}

      Enum.any?(changed, &wide?(graph, &1)) ->
        %{skip: [], suites: []}

      true ->
        changed = MapSet.new(changed)

        untouched =
          for {module, file} <- bounds.declarations,
              MapSet.disjoint?(closure(graph, [file], bounds), changed),
              do: module

        %{skip: Enum.sort(untouched), suites: []}
    end
  end

  @doc "The ExUnit filters that leave out the tests of the declarations `run` skips."
  @spec exclude(map()) :: [{:derived, String.t()}]
  def exclude(run), do: for(module <- Map.get(run, :derived_skip, []), do: {:derived, module})

  @doc "Whether `run` leaves out a test tagged `tags`."
  @spec skipped?(map(), map()) :: boolean()
  def skipped?(run, %{derived: module}), do: module in Map.get(run, :derived_skip, [])
  def skipped?(_run, _tags), do: false

  defp wide?(graph, path) do
    path in graph.globals or path in graph.tests or
      Path.basename(path) in ["test_helper.exs", "mix.exs"] or
      Settings.test_tree?(graph.settings, path) or
      not RawFile.exists?(Path.join(graph.root, path))
  end

  defp kit?(graph, changed, bounds) do
    kits =
      for {file, _edges} <- graph.edges, project = kit_project(file), do: {project, file}

    holding = for {project, file} <- kits, read(graph, file) =~ @kit, uniq: true, do: project
    kits = for {project, file} <- kits, project in holding, do: file
    kits = closure(graph, kits, bounds)
    Enum.any?(changed, &MapSet.member?(kits, &1))
  end

  # The project whose `test_kit/` holds `path`.
  defp kit_project(path) do
    case Path.split(path) do
      ["test_kit" | _] -> "."
      [group, name, "test_kit" | _] when group in ["apps", "packages"] -> group <> "/" <> name
      _other -> nil
    end
  end

  # The declarations with their files, and the edges from one to a domain its `domain:` option alone makes.
  defp bounds(graph) do
    domains = for {file, _edges} <- graph.edges, read(graph, file) =~ @domain, do: file

    declarations =
      Enum.uniq(
        for domain <- domains,
            parts <- Map.get(graph.names, domain, []),
            [file] <- [Map.get(graph.defs, parts, [])],
            file != domain,
            do: {Enum.join(parts, "."), file}
      )

    cut =
      for {_module, file} <- declarations, into: %{} do
        {file,
         for(
           domain <- domains,
           domain in Map.get(graph.edges, file, []),
           only_option?(graph, file, domain),
           do: domain
         )}
      end

    %{declarations: declarations, cut: cut}
  end

  # A cut domain is a leaf: its own change counts, what it names does not.
  defp closure(graph, files, bounds) do
    reached = walk(graph, files, MapSet.new(files), bounds.cut)
    for file <- reached, domain <- Map.get(bounds.cut, file, []), into: reached, do: domain
  end

  defp walk(_graph, [], seen, _cut), do: seen

  defp walk(graph, [file | rest], seen, cut) do
    next =
      for other <- Map.get(graph.edges, file, []) -- Map.get(cut, file, []),
          not MapSet.member?(seen, other),
          do: other

    walk(graph, next ++ rest, Enum.reduce(next, seen, &MapSet.put(&2, &1)), cut)
  end

  defp only_option?(graph, file, domain) do
    source = read(graph, file)

    Enum.all?(TestClosure.defined(read(graph, domain)), fn parts ->
      name = Enum.join(parts, ".")
      last = List.last(parts)
      rest = String.replace(source, ~r/\bdomain:\s*(?:#{name}|#{last})\b(?!\.)/, "")

      not Regex.match?(~r/\b#{Regex.escape(name)}(?!\w|\.[A-Z])/, rest) and
        not Regex.match?(~r/(?<![\w.])#{last}\.[a-z_]/, rest)
    end)
  end

  defp read(graph, path) do
    case RawFile.read(Path.join(graph.root, path)) do
      {:ok, text} -> text
      {:error, _reason} -> ""
    end
  end
end
