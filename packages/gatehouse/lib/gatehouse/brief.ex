defmodule Gatehouse.Brief do
  @moduledoc """
  What an agent needs to edit one context, read from declarations at run time
  (`verification/FR-047`): its layer, rank and allowed callees and its exports
  (the context declaration), its Ash domains with their resources and actions, the
  requirements whose spec text names its modules, the command for its tests
  (with the tests `openspec/promoted.tsv` carries that name its modules) and
  the `precommit` steps that cover its files, each with its fix.

  `brief:` in `.gatehouse.exs` names `trees:`, each `{app, lib}` an app
  directory and the lib directory holding its contexts, and `tests:`, the
  test directory under each app. `contexts:` and `namespace:` default to the
  `graph:` section's. It writes no file. `--gates` and `--codemap` print the
  gate table and the codemap's tables instead (`testing/FR-1039`).
  """

  alias Gatehouse.Graph.Contexts

  @compile {:no_warn_undefined, [Ash.Domain.Info, Ash.Resource.Info]}

  @type t :: %{
          context: String.t(),
          layer: atom() | nil,
          rank: pos_integer() | nil,
          callees: [String.t()],
          exports: [String.t()],
          domains: [
            %{domain: String.t(), resources: [%{resource: String.t(), actions: [atom()]}]}
          ],
          requirements: [String.t()],
          test_command: String.t() | nil,
          gates: [%{step: String.t(), scope: String.t(), fix: String.t()}]
        }

  @doc """
  The `brief:` settings under `root` with the `graph:` defaults merged in, or
  `{:error, names}` with the declared names when `brief:` names no `trees:`.
  """
  @spec settings(Path.t()) :: {:ok, keyword()} | {:error, [String.t()]}
  def settings(root \\ Gatehouse.Config.root()) do
    config = Gatehouse.Config.read(root)
    graph = Keyword.get(config, :graph, [])
    brief = Keyword.get(config, :brief, [])

    settings =
      [contexts: graph[:contexts], namespace: graph[:namespace]]
      |> Keyword.merge(brief)
      |> Keyword.merge(root: root, config: config)

    if settings[:trees],
      do: {:ok, settings},
      else: {:error, settings |> declaration() |> Map.keys() |> Enum.sort()}
  end

  @doc "The contexts `settings` declare, inline or in the file they name, `%{}` when they declare none."
  @spec declaration(keyword()) :: %{String.t() => keyword()}
  def declaration(settings) do
    settings[:root] |> Contexts.load(settings[:contexts]) |> Map.new()
  end

  @doc """
  The brief of `name` (`Webhooks` or `MyApp.Webhooks`), or `{:error, names}`
  with the declared names. `opts` override the settings: `declaration:`,
  `modules:` (the compiled modules to read domains from; the trees' apps' by
  default), `specs:` (`[{capability, text}]`) and `planner:`
  (`(scope, paths -> :skip | {:run, argv})`).
  """
  @spec brief(String.t(), keyword()) :: {:ok, t()} | {:error, [String.t()]}
  def brief(name, settings) do
    declaration = Keyword.get_lazy(settings, :declaration, fn -> declaration(settings) end)
    context = String.replace_prefix(name, inspect(settings[:namespace]) <> ".", "")

    case declaration do
      %{^context => entry} -> {:ok, build(context, entry, declaration, settings)}
      _ -> {:error, declaration |> Map.keys() |> Enum.sort()}
    end
  end

  defp build(context, entry, declaration, settings) do
    names = Map.keys(declaration)

    owned =
      settings
      |> Keyword.get_lazy(:modules, fn -> app_modules(settings[:trees]) end)
      |> Enum.filter(&(owner(&1, names, settings[:namespace]) == context))

    files = files(settings, context, names)

    %{
      context: context,
      layer: entry[:layer],
      rank: entry[:rank],
      callees: callees(context, declaration),
      exports: exports(entry, owned),
      domains: domains(owned),
      requirements:
        requirements(
          Enum.map(owned, &inspect/1),
          Keyword.get_lazy(settings, :specs, fn -> specs(settings) end)
        ),
      test_command: test_command(files, promoted_tests(settings, context) -- files, settings),
      gates:
        gates(files, Keyword.get_lazy(settings, :planner, fn -> planner(settings) end), settings)
    }
  end

  @doc """
  The contexts `context` may name: `:l1` contexts of lower rank for a ranked
  `:l1` context, every other `:l1` for an unranked one, every `:l1` and `:l2`
  for `:l2`, and every other context for `:l3` or one with no layer.
  """
  @spec callees(String.t(), map()) :: [String.t()]
  def callees(context, declaration) do
    entry = declaration[context]

    declaration
    |> Map.delete(context)
    |> Enum.filter(fn {_name, other} -> may_call?(entry, other) end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  defp may_call?(entry, other) do
    case {entry[:layer], other[:layer], entry[:rank]} do
      {:l1, :l1, rank} when is_integer(rank) -> is_integer(other[:rank]) and other[:rank] < rank
      {:l1, :l1, _unranked} -> true
      {:l1, _, _} -> false
      {:l2, layer, _} -> layer in [:l1, :l2]
      _ -> true
    end
  end

  defp app_modules(trees) do
    for {dir, _lib} <- trees,
        {:ok, app} <- [app_name(dir)],
        :ok == Application.ensure_loaded(app),
        {:ok, modules} = :application.get_key(app, :modules),
        module <- modules,
        do: module
  end

  defp app_name(dir) do
    {:ok, dir |> Path.basename() |> String.to_existing_atom()}
  rescue
    ArgumentError -> :error
  end

  @doc "The context among `names` that `module` belongs to; the namespace's own outside them, nil outside it."
  @spec owner(module(), [String.t()], module()) :: String.t() | nil
  def owner(module, names, namespace) do
    prefix = Module.split(namespace)
    parts = Module.split(module)

    if List.starts_with?(parts, prefix) do
      case Enum.drop(parts, length(prefix)) do
        [segment | _] -> if segment in names, do: segment, else: inspect(namespace)
        [] -> inspect(namespace)
      end
    end
  end

  @doc "The Ash domains among `modules`, each with its resources and their action names."
  def domains(modules) do
    for module <- Enum.sort(modules), domain?(module) do
      resources =
        for resource <- Ash.Domain.Info.resources(module) do
          %{
            resource: inspect(resource),
            actions: Enum.map(Ash.Resource.Info.actions(resource), & &1.name)
          }
        end

      %{domain: inspect(module), resources: Enum.sort_by(resources, & &1.resource)}
    end
  end

  defp exports(entry, owned) do
    generated =
      for module <- owned,
          domain?(module),
          exported <- [module | Ash.Domain.Info.resources(module)],
          do: exported

    (entry[:exports] || [])
    |> Enum.concat(generated)
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.map(&inspect/1)
  end

  defp domain?(module) do
    Code.ensure_loaded?(module) and function_exported?(module, :spark_is, 0) and
      module.spark_is() == Ash.Domain
  end

  @doc """
  The requirements in `specs` (`[{capability, text}]`) whose text names one of
  `module_names`: the heading's id, or `capability: title` for a heading with none.
  """
  @spec requirements([String.t()], [{String.t(), String.t()}]) :: [String.t()]
  def requirements([], _specs), do: []

  def requirements(module_names, specs) do
    pattern =
      ~r/(?<![\w.])(?:#{Enum.map_join(module_names, "|", &Regex.escape/1)})(?![\w])/

    for {capability, text} <- specs,
        [heading | body] <- requirement_sections(text),
        Regex.match?(pattern, heading <> "\n" <> Enum.join(body, "\n")),
        uniq: true,
        do: requirement_id(capability, heading)
  end

  defp requirement_sections(text) do
    text
    |> String.split(~r/^(?=### Requirement:)/m)
    |> Enum.filter(&String.starts_with?(&1, "### Requirement:"))
    |> Enum.map(&String.split(&1, "\n"))
  end

  defp requirement_id(capability, heading) do
    case Regex.run(~r/`([a-z0-9-]+\/FR-\d+[a-z]?)`/, heading) do
      [_, id] ->
        id

      nil ->
        "#{capability}: " <> String.trim(String.replace_prefix(heading, "### Requirement:", ""))
    end
  end

  defp specs(settings) do
    openspec = Keyword.get(settings[:config], :openspec, [])[:root] || "openspec"

    for path <-
          [settings[:root], openspec, "specs/*/spec.md"]
          |> Path.join()
          |> Path.wildcard()
          |> Enum.sort(),
        do: {path |> Path.dirname() |> Path.basename(), File.read!(path)}
  end

  @doc "The files of `context` under the settings' root: its lib and test trees."
  @spec files(keyword(), String.t(), [String.t()]) :: [String.t()]
  def files(settings, context, names) do
    root = settings[:root]

    if context == inspect(settings[:namespace]),
      do: namespace_files(root, settings, names),
      else: context_files(root, settings, Macro.underscore(context))
  end

  defp namespace_files(root, settings, names) do
    dirs = Enum.map(names, &Macro.underscore/1)

    lib =
      for {app, lib} <- settings[:trees],
          path <- Path.wildcard(Path.join([root, lib, "*.ex"])),
          Path.basename(path, ".ex") not in dirs,
          do: {app, Path.relative_to(path, root)}

    tests =
      for {app, path} <- lib,
          test = Path.join([app, settings[:tests], Path.basename(path, ".ex") <> "_test.exs"]),
          File.exists?(Path.join(root, test)),
          do: test

    Enum.map(lib, &elem(&1, 1)) ++ tests
  end

  defp context_files(root, settings, dir) do
    settings[:trees]
    |> Enum.flat_map(fn {app, lib} ->
      tests = Path.join(app, settings[:tests])

      [Path.join(lib, dir), Path.join(tests, dir)]
      |> Enum.flat_map(&Path.wildcard(Path.join([root, &1, "**/*.{ex,exs}"])))
      |> Enum.concat(Path.wildcard(Path.join([root, lib, dir <> ".ex"])))
      |> Enum.concat(Path.wildcard(Path.join([root, tests, dir <> "_test.exs"])))
    end)
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.sort()
  end

  @doc false
  @spec promoted_tests(keyword(), String.t()) :: [String.t()]
  def promoted_tests(settings, context) do
    root = settings[:root]
    namespace = inspect(settings[:namespace])
    openspec = Keyword.get(settings[:config] || [], :openspec, [])[:root] || "openspec"
    module = ~r/(?<![\w.])#{Regex.escape(namespace <> "." <> context)}(?![\w])/

    rows =
      case File.read(Path.join([root, openspec, "promoted.tsv"])) do
        {:ok, text} when context != namespace -> String.split(text, "\n", trim: true)
        _none -> []
      end

    Enum.sort(
      for row <- rows,
          not String.starts_with?(row, "#"),
          [_change, _test, live | _] <- [String.split(row, "\t")],
          {:ok, source} <- [File.read(Path.join(root, live))],
          Regex.match?(module, source),
          uniq: true,
          do: live
    )
  end

  defp test_command(files, promoted, settings) do
    tests = settings[:tests]

    own =
      for {app, _lib} <- settings[:trees],
          file <- files,
          String.starts_with?(file, Path.join(app, tests) <> "/"),
          do: {app, test_target(String.replace_prefix(file, app <> "/", ""), tests)}

    carried =
      for path <- promoted,
          [app, rel] <- [String.split(path, "/test/", parts: 2)],
          do: {app, Path.join("test", rel)}

    targets = Enum.uniq(own ++ carried)

    commands =
      for app <- targets |> Enum.map(&elem(&1, 0)) |> Enum.uniq(),
          do: "(cd #{app} && mix test " <> Enum.join(for({^app, t} <- targets, do: t), " ") <> ")"

    if commands != [], do: Enum.join(commands, "; ")
  end

  defp test_target(path, tests) do
    case path |> String.replace_prefix(tests <> "/", "") |> Path.split() do
      [_file] -> path
      [dir | _] -> Path.join(tests, dir)
    end
  end

  @doc "The `precommit` steps whose scope covers `files`, or that run whole, with their fixes."
  def gates(files, planner, settings) do
    for step <- Gatehouse.Gates.steps(:precommit, settings[:config]),
        Gatehouse.Planner.plan(step, files, planner) != :skip do
      %{
        step: step.name,
        scope: if(Gatehouse.Planner.scoped?(step), do: "diff", else: "whole"),
        fix: Gatehouse.Gates.fix_text(step.fix)
      }
    end
  end

  defp planner(settings), do: Gatehouse.Planner.function(settings[:config])

  @doc "The brief as text."
  @spec to_text(t(), keyword()) :: String.t()
  def to_text(brief, settings) do
    rank = if brief.rank, do: ", rank #{brief.rank}", else: ""

    """
    #{brief.context}: layer #{brief.layer || "none"}#{rank}
    May call: #{list(brief.callees)}
    Exports: #{list(brief.exports)}

    Domains:
    #{domains_text(brief.domains)}
    Requirements naming its modules: #{list(brief.requirements)}

    Tests: #{brief.test_command || "none under #{test_dirs(settings)}"}

    precommit steps on its files:
    #{Enum.map_join(brief.gates, "\n", &"  #{&1.step} (#{&1.scope}): #{&1.fix}")}
    """
  end

  defp test_dirs(settings),
    do:
      Enum.map_join(settings[:trees], " or ", fn {app, _} -> Path.join(app, settings[:tests]) end)

  defp domains_text([]), do: "  none\n"

  defp domains_text(domains) do
    Enum.map_join(domains, "", fn domain ->
      "  #{domain.domain}\n" <>
        Enum.map_join(domain.resources, "", fn resource ->
          "    #{resource.resource}: #{Enum.join(resource.actions, ", ")}\n"
        end)
    end)
  end

  defp list([]), do: "none"
  defp list(items), do: Enum.join(items, ", ")

  @doc """
  Prints the brief `argv` names (`<Context> [--json]`, `--change <id>` for
  the contexts a change names, by `Gatehouse.Brief.Change`, or `--gates` and
  `--codemap` for the generated gate and codemap tables) for the project
  under `root`, or raises with the declared names or the open changes.
  `overrides` replace settings, as `brief/2`'s `opts` do.
  """
  @spec main([String.t()], Path.t(), keyword()) :: :ok
  def main(argv, root \\ Gatehouse.Config.root(), overrides \\ []) do
    {opts, args} =
      OptionParser.parse!(argv,
        strict: [json: :boolean, change: :string, gates: :boolean, codemap: :boolean]
      )

    case {args, opts[:change], opts[:json], opts[:gates], opts[:codemap]} do
      {[], nil, nil, true, _codemap} ->
        Mix.shell().info(Gatehouse.Table.text(Gatehouse.Config.read(root)))

      {[], nil, nil, nil, true} ->
        Mix.shell().info(Gatehouse.Codemap.text(root))

      {[], id, nil, nil, nil} when is_binary(id) ->
        change(id, root, overrides)

      {[name], nil, _json, nil, nil} ->
        context(name, opts, root, overrides)

      _ ->
        Mix.raise(
          "usage: mix gatehouse.brief <Context> [--json] | --change <id> | --gates | --codemap"
        )
    end
  end

  defp context(name, opts, root, overrides) do
    with {:ok, settings} <- settings(root),
         settings = Keyword.merge(settings, overrides),
         {:ok, brief} <- brief(name, settings) do
      Mix.shell().info(if opts[:json], do: to_json(brief), else: to_text(brief, settings))
    else
      {:error, names} -> Mix.raise(error(names, root))
    end
  end

  defp change(id, root, overrides) do
    with {:ok, settings} <- settings(root),
         {:ok, text} <- Gatehouse.Brief.Change.text(id, Keyword.merge(settings, overrides)) do
      Mix.shell().info(text)
    else
      {:error, message} when is_binary(message) -> Mix.raise(message)
      {:error, names} -> Mix.raise(error(names, root))
    end
  end

  defp error(names, root) do
    case settings(root) do
      {:ok, settings} ->
        where = if is_binary(settings[:contexts]), do: settings[:contexts], else: ".gatehouse.exs"
        "unknown context; #{where} declares: #{Enum.join(names, ", ")}"

      {:error, _names} ->
        "`.gatehouse.exs` has no `brief: [trees: [{app, lib}], tests: dir]` section " <>
          "naming where the contexts live" <>
          if(names == [], do: "", else: "\nDeclared contexts: #{Enum.join(names, ", ")}")
    end
  end

  @doc "The brief as JSON."
  @spec to_json(t()) :: String.t()
  def to_json(brief), do: JSON.encode!(brief)
end
