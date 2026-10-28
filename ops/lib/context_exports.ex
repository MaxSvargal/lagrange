defmodule Ops.ContextExports do
  @moduledoc """
  The public surface of each context, `platform/FR-003`.

  `ops/contexts.exs` declares, per context, its layer and the modules other
  contexts and the web apps may name. Each Ash domain in `ash_domains` and
  its resources are exported without being listed (`platform/FR-030`). This
  module reads every cross-context reference in the packages' lib trees by
  full module name and reports each one whose target is not exported, each
  listed export nothing in this repository names, and each context whose listed count
  differs from its ceiling in `ops/baselines/context_exports.tsv`
  (`platform/FR-031`).

  A context is a directory under a tree `Ops.DomainGraph.package_roots/0` names, plus
  `Lagrange` for the modules beside the directories. A file outside every
  context (`lib/mix`, a package's other modules) may name only exported
  modules. An export covers its own module and none nested in it. A module a
  file defines is not a reference from that file.
  """

  @root Path.expand("../..", __DIR__)
  @substrate ~w(packages/lagrange_resource/lib)
  @declaration "ops/contexts.exs"
  @ceilings "ops/baselines/context_exports.tsv"

  @behaviour Gatehouse.Graph.Source

  @doc """
  The lib trees whose files are callers, relative to `repo_root`: every
  package's but the substrate's (`#{Enum.join(@substrate, ", ")}`), whose
  modules every context compiles against and which is no context.
  """
  def callers(repo_root \\ @root) do
    for lib <- Path.wildcard(Path.join(repo_root, "packages/*/lib")),
        relative = Path.relative_to(lib, repo_root),
        relative not in @substrate,
        do: relative
  end

  @doc "The declaration path, relative to the repository root."
  def declaration_path, do: @declaration

  @doc "The declaration `ops/contexts.exs` under `repo_root`."
  def contexts(repo_root) do
    {declaration, _binding} = repo_root |> Path.join(@declaration) |> Code.eval_file()
    declaration
  end

  @doc "The full module name of every `Lagrange` module named in `path`."
  def references(path),
    do:
      path
      |> Ops.DomainGraph.walk()
      |> Gatehouse.Graph.References.full_names(Ops.DomainGraph.namespace())

  @doc "The context of the real tree that `module` belongs to, or nil."
  def owner(module), do: owner(module, Ops.DomainGraph.nodes())

  @doc "The context among `names` that `module` belongs to, or nil outside `Lagrange`."
  def owner(module, names) do
    case Module.split(module) do
      ["Lagrange", segment | _] -> if segment in names, do: segment, else: "Lagrange"
      ["Lagrange"] -> "Lagrange"
      _ -> nil
    end
  end

  @doc """
  Every reference under `repo_root` from a file to a module of another context
  among `names`, as `{file, module}` with `file` relative to `repo_root`.

  A name that no file under `repo_root` defines, by `defmodule` or by a macro
  in a lib file, is not a module and is not counted: a registered process
  name, a bare namespace, or a module from `test/support`.
  """
  def measure(repo_root, names) do
    paths =
      for caller <- callers(repo_root),
          path <- Path.wildcard(Path.join([repo_root, caller, "**/*.ex"])),
          not Ops.TestKitPaths.test_kit?(path),
          do: path

    if paths == [], do: raise("no package lib under #{repo_root}")

    parsed =
      paths
      |> Task.async_stream(
        &{&1, MapSet.new(Gatehouse.Graph.References.defined(&1)), references(&1)},
        ordered: true,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, row} -> row end)

    defined = Enum.reduce(parsed, MapSet.new(), fn {_, own, _}, acc -> MapSet.union(acc, own) end)

    for {path, own, references} <- parsed,
        file = Path.relative_to(path, repo_root),
        from = caller_owner(file, names),
        module <- references,
        not MapSet.member?(own, module),
        to = owner(module, names),
        to != nil and to != from,
        MapSet.member?(defined, module) or compiled_from_lib?(module),
        do: {file, module}
  after
    Gatehouse.SourceCache.save()
  end

  defp compiled_from_lib?(module) do
    with true <- Code.ensure_loaded?(module),
         source when is_list(source) <- module.module_info(:compile)[:source] do
      source = List.to_string(source)
      Enum.any?(callers(), &String.contains?(source, "/" <> &1 <> "/"))
    else
      _ -> false
    end
  end

  defp caller_owner(file, names) do
    case Enum.find(Ops.DomainGraph.package_roots(), &String.starts_with?(file, &1 <> "/")) do
      nil ->
        :outside

      root ->
        relative = Path.relative_to(file, root)

        context =
          if String.contains?(relative, "/"),
            do: relative |> String.split("/") |> hd() |> Macro.camelize(),
            else: relative |> Path.rootname() |> Macro.camelize()

        if context in names, do: context, else: "Lagrange"
    end
  end

  @doc "The configured Ash domains, each with the resources it declares."
  def domains do
    for domain <- Ops.Gates.Runs.ash_domains(),
        do: {domain, Ash.Domain.Info.resources(domain)}
  end

  @doc """
  Every context's exports: what `declaration` lists, plus each domain of
  `domains` and its resources, credited to the context that owns its name.
  """
  def exports(declaration, domains \\ domains()) do
    names = Map.keys(declaration)

    Gatehouse.Graph.Contexts.exports(
      declaration,
      domains |> generated() |> Enum.group_by(&owner(&1, names))
    )
  end

  defp generated(domains),
    do: Enum.flat_map(domains, fn {domain, resources} -> [domain | resources] end)

  @doc """
  Each `{file, module}` under `repo_root` that names a module of another
  context which is not exported, once per pair, sorted. A module an entry's
  `exports_to` grants, as `{module, [context]}`, is exported to those
  contexts alone.
  """
  def violations(repo_root, declaration, domains \\ domains()) do
    names = Map.keys(declaration)

    exported =
      for {_name, modules} <- exports(declaration, domains),
          module <- modules,
          into: MapSet.new(),
          do: module

    granted = granted(declaration)

    repo_root
    |> measure(names)
    |> Enum.reject(fn {file, module} ->
      MapSet.member?(exported, module) or
        caller_owner(file, names) in Map.get(granted, module, [])
    end)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp granted(declaration) do
    for {_name, entry} <- declaration,
        {module, contexts} <- entry[:exports_to] || [],
        reduce: %{} do
      acc -> Map.update(acc, module, contexts, &(&1 ++ contexts))
    end
  end

  @doc "Each listed export that no file outside its context names, sorted."
  def unused(repo_root, declaration) do
    named = repo_root |> measure(Map.keys(declaration)) |> MapSet.new(&elem(&1, 1))
    Gatehouse.Graph.Contexts.unused(declaration, named)
  end

  @doc "Each listed export that `domains` already exports, sorted."
  def generated_listings(declaration, domains \\ domains()) do
    generated = domains |> generated() |> MapSet.new()

    declaration
    |> listed()
    |> Enum.filter(&MapSet.member?(generated, &1))
    |> Enum.sort()
  end

  defp listed(declaration) do
    for {_name, entry} <- declaration, module <- entry[:exports], uniq: true, do: module
  end

  @doc "The ceilings path, relative to the repository root."
  def ceilings_path, do: @ceilings

  @doc "The committed ceiling of each context's listed exports under `repo_root`."
  def ceilings(repo_root) do
    repo_root |> Path.join(@ceilings) |> File.read!() |> read_ceilings()
  end

  @doc "The `name<TAB>count` rows of a ceilings file's `text`, comment lines skipped."
  def read_ceilings(text) do
    text
    |> String.split("\n", trim: true)
    |> Enum.reject(&String.starts_with?(&1, "#"))
    |> Map.new(fn line ->
      [name, ceiling | _annotation] = String.split(line, "\t")
      {name, String.to_integer(ceiling)}
    end)
  end

  @doc """
  `{context, count, ceiling}` for each context of `declaration` whose listed
  count is not its ceiling (`nil` when it has none), sorted.
  """
  def ceiling_drift(declaration, ceilings) do
    for {name, entry} <- Enum.sort(declaration),
        count = length(entry[:exports]),
        ceiling = Map.get(ceilings, name),
        count != ceiling,
        do: {name, count, ceiling}
  end

  @doc "The ceilings file for `declaration`, one `context<TAB>count` line each."
  def to_ceilings(declaration) do
    lines =
      for {name, entry} <- Enum.sort(declaration), do: "#{name}\t#{length(entry[:exports])}\n"

    """
    # The ceiling of each context's listed exports (platform/FR-031). Lower a
    # number when its context lists fewer; raising one is a reviewed decision.
    """ <> Enum.join(lines)
  end

  @doc """
  The declaration source for the tree under `repo_root`: one entry per context
  in `layers`, exporting every module of it named from outside.
  """
  def seed(repo_root, layers, domains \\ domains()) do
    names = Map.keys(layers)
    generated = domains |> generated() |> MapSet.new()

    reached =
      repo_root
      |> measure(names)
      |> Enum.map(&elem(&1, 1))
      |> Enum.uniq()
      |> Enum.reject(&MapSet.member?(generated, &1))
      |> Enum.group_by(&owner(&1, names))

    entries =
      Enum.map_join(Enum.sort(names), ",\n", fn name ->
        exports = reached |> Map.get(name, []) |> Enum.sort() |> Enum.map_join(", ", &inspect/1)
        "#{inspect(name)} => [layer: #{inspect(Map.fetch!(layers, name))}, exports: [#{exports}]]"
      end)

    header = """
    # Each context's layer (ADR 0008) and the modules other contexts and the
    # packages may name (`platform/FR-003`). Read by `Ops.DomainGraph`
    # and `Ops.ContextExports`; nothing in a release reads it.
    #
    # A new reference into another context names one of its exports, or adds
    # the module to that context's `exports` in the same diff. An export covers
    # its own module only. Ash domains and their resources are exported
    # without being listed (`platform/FR-030`), and an export nothing outside
    # names fails. `ops/baselines/context_exports.tsv` caps each context's
    # count (`platform/FR-031`).
    """

    IO.iodata_to_binary(Code.format_string!(header <> "%{\n" <> entries <> "\n}\n")) <> "\n"
  end

  @impl Gatehouse.Graph.Source
  def edges(root, _graph) do
    names = root |> contexts() |> Map.keys()

    for {{from, module}, count} <-
          root
          |> measure(names)
          |> Enum.frequencies_by(fn {file, module} -> {caller_owner(file, names), module} end),
        do: {from, module, count}
  end

  @impl Gatehouse.Graph.Source
  def exported(root, _graph) do
    names = root |> contexts() |> Map.keys()
    domains() |> generated() |> Enum.group_by(&owner(&1, names))
  end
end
