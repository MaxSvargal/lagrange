if !Code.ensure_loaded?(Ops.SourceCache), do: Code.require_file("source_cache.ex", __DIR__)

if !Code.ensure_loaded?(Ops.DomainGraph) do
  Code.require_file("domain_graph.ex", __DIR__)
end

defmodule Ops.ContextExports do
  @moduledoc """
  The public surface of each context, `platform/FR-003`.

  `ops/contexts.exs` declares, per context, its layer and the modules other
  contexts and the web apps may name. Each Ash domain in `ash_domains` and
  its resources are exported without being listed (`platform/FR-030`). This
  module reads every cross-context reference in the umbrella's lib trees by
  full module name and reports each one whose target is not exported, each
  listed export nothing outside names, and each context whose listed count
  differs from its ceiling in `ops/baselines/context_exports.tsv`
  (`platform/FR-031`).

  Like `Ops.DomainGraph`, it is not compiled into any application:
  `ops/scripts/context_exports.exs`, the `context_exports` precommit step, and
  the tests load it with `Code.require_file/2`.

  A context is a directory under `apps/axonn/lib/axonn`, plus `Axonn` for the
  modules beside the directories. A file outside every context (`application.ex`,
  `lib/mix`, `axonn_web`, `axonn_admin`) may name only exported modules. An
  export covers its own module and none nested in it. A module a file
  defines is not a reference from that file.
  """

  @callers ~w(apps/axonn/lib apps/axonn_web/lib apps/axonn_admin/lib packages/axonn_engine/lib packages/axonn_platform/lib packages/axonn_model_access/lib)
  @source_root "apps/axonn/lib/axonn"
  @declaration "ops/contexts.exs"
  @ceilings "ops/baselines/context_exports.tsv"

  @doc "The lib trees whose files are callers, relative to the repository root."
  def callers, do: @callers

  @doc "The declaration path, relative to the repository root."
  def declaration_path, do: @declaration

  @doc "The declaration `ops/contexts.exs` under `repo_root`."
  def contexts(repo_root) do
    {declaration, _binding} = repo_root |> Path.join(@declaration) |> Code.eval_file()
    declaration
  end

  @doc "The full module name of every `Axonn` module named in `path`."
  def references(path), do: path |> Ops.DomainGraph.walk() |> Enum.flat_map(&full_names/1)

  defp full_names({:alias, parts}), do: [Module.concat(parts)]
  defp full_names({:via, parts}), do: [Module.concat(parts)]
  defp full_names({:atom, parts}), do: [Module.concat(parts)]
  defp full_names({:concat, parts, true}), do: [Module.concat(parts)]
  defp full_names({:concat, _parts, false}), do: []

  defp full_names({:multi, base, suffixes}) do
    case base do
      [:Axonn] -> Enum.map(suffixes, &Module.concat([:Axonn | &1]))
      _ -> Enum.map(suffixes, &Module.concat(base ++ &1))
    end
  end

  @doc "The context of the real tree that `module` belongs to, or nil."
  def owner(module), do: owner(module, ["Axonn" | Ops.DomainGraph.nodes()] -- ["Application"])

  @doc "The context among `names` that `module` belongs to, or nil outside `Axonn`."
  def owner(module, names) do
    case Module.split(module) do
      ["Axonn", segment | _] -> if segment in names, do: segment, else: "Axonn"
      ["Axonn"] -> "Axonn"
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
      for caller <- @callers,
          path <- Path.wildcard(Path.join([repo_root, caller, "**/*.ex"])),
          not Ops.TestKitPaths.test_kit?(path),
          do: path

    parsed =
      paths
      |> Task.async_stream(&{&1, MapSet.new(defined(&1)), references(&1)},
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
    Ops.SourceCache.save()
  end

  defp compiled_from_lib?(module) do
    with true <- Code.ensure_loaded?(module),
         source when is_list(source) <- module.module_info(:compile)[:source] do
      source = List.to_string(source)
      Enum.any?(@callers, &String.contains?(source, "/" <> &1 <> "/"))
    else
      _ -> false
    end
  end

  @doc "The modules `path` defines with `defmodule` or `defprotocol`, nested ones included."
  def defined(path) do
    Ops.SourceCache.fetch(
      __MODULE__,
      :defined,
      path,
      &(&1 |> Code.string_to_quoted!() |> defined([]))
    )
  end

  defp defined({definer, _, [{:__aliases__, _, parts}, [do: body]]}, prefix)
       when definer in [:defmodule, :defprotocol] and is_list(parts) do
    if Enum.all?(parts, &is_atom/1) do
      name = prefix ++ parts
      [Module.concat(name) | defined(body, name)]
    else
      defined(body, prefix)
    end
  end

  defp defined({left, _, right}, prefix), do: defined(left, prefix) ++ defined(right, prefix)
  defp defined({left, right}, prefix), do: defined(left, prefix) ++ defined(right, prefix)
  defp defined(list, prefix) when is_list(list), do: Enum.flat_map(list, &defined(&1, prefix))
  defp defined(_leaf, _prefix), do: []

  defp caller_owner(file, names) do
    root =
      Enum.find(
        [@source_root | Ops.DomainGraph.package_roots()],
        @source_root,
        &String.starts_with?(file, &1 <> "/")
      )

    case Path.relative_to(file, root) do
      ^file ->
        if file == "apps/axonn/lib/axonn.ex", do: "Axonn", else: :outside

      "application.ex" ->
        :outside

      relative ->
        context =
          if String.contains?(relative, "/"),
            do: relative |> String.split("/") |> hd() |> Macro.camelize(),
            else: relative |> Path.rootname() |> Macro.camelize()

        if context in names, do: context, else: "Axonn"
    end
  end

  @doc "The configured Ash domains, each with the resources it declares."
  def domains do
    for domain <- Application.get_env(:axonn, :ash_domains, []),
        do: {domain, Ash.Domain.Info.resources(domain)}
  end

  @doc """
  Every context's exports: what `declaration` lists, plus each domain of
  `domains` and its resources, credited to the context that owns its name.
  """
  def exports(declaration, domains \\ domains()) do
    names = Map.keys(declaration)
    listed = Map.new(declaration, fn {name, entry} -> {name, entry[:exports]} end)

    domains
    |> generated()
    |> Enum.group_by(&owner(&1, names))
    |> Enum.reduce(listed, fn {name, modules}, acc ->
      Map.update(acc, name, modules, &(&1 ++ modules))
    end)
    |> Map.new(fn {name, modules} -> {name, modules |> Enum.uniq() |> Enum.sort()} end)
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

    declaration
    |> listed()
    |> Enum.reject(&MapSet.member?(named, &1))
    |> Enum.sort()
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
    # Each context's layer (ADR 0008) and the modules other contexts, the shell
    # and the web apps may name (`platform/FR-003`). Read by `Ops.DomainGraph`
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
end
