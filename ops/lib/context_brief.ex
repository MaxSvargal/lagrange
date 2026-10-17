if !Code.ensure_loaded?(Ops.ContextExports), do: Code.require_file("context_exports.ex", __DIR__)
if !Code.ensure_loaded?(Ops.Gates), do: Code.require_file("gates.ex", __DIR__)

defmodule Ops.ContextBrief do
  @moduledoc """
  What an agent needs to edit one context, read from declarations at run time
  (`verification/FR-047`): its layer, rank and allowed callees and its exports
  (`ops/contexts.exs`), its Ash domains with their resources and actions, the
  requirements whose spec text names its modules, the command for its tests
  and the `precommit` steps that cover its files, each with its fix.

  Loaded by `mix axonn.context.brief` with `Code.require_file/2`; it writes
  no file.
  """

  @root Path.expand("../..", __DIR__)
  @tests "apps/axonn/test/axonn"
  @trees [
    {"apps/axonn", "apps/axonn/lib/axonn"},
    {"packages/axonn_platform", "packages/axonn_platform/lib/axonn"},
    {"packages/axonn_model_access", "packages/axonn_model_access/lib/axonn"}
  ]

  @type t :: %{
          context: String.t(),
          layer: atom(),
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

  @doc "The declared contexts of `ops/contexts.exs`."
  @spec declaration() :: %{String.t() => keyword()}
  def declaration, do: Ops.ContextExports.contexts(@root)

  @doc """
  The brief of `name` (`Webhooks` or `Axonn.Webhooks`), or `{:error, names}`
  with the declared names. `opts`: `declaration:`, `modules:` (the compiled
  modules to read domains from; `:axonn`'s by default), `root:`, `specs:`
  (`[{capability, text}]`) and `planner:` (`(scope, paths -> :skip | {:run, argv})`).
  """
  @spec brief(String.t(), keyword()) :: {:ok, t()} | {:error, [String.t()]}
  def brief(name, opts \\ []) do
    declaration = Keyword.get_lazy(opts, :declaration, &declaration/0)
    context = String.replace_prefix(name, "Axonn.", "")

    case declaration do
      %{^context => entry} -> {:ok, build(context, entry, declaration, opts)}
      _ -> {:error, declaration |> Map.keys() |> Enum.sort()}
    end
  end

  defp build(context, entry, declaration, opts) do
    root = Keyword.get(opts, :root, @root)
    names = Map.keys(declaration)
    owned = opts |> Keyword.get_lazy(:modules, &app_modules/0) |> owned_by(context, names)
    files = files(root, context, names)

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
          Keyword.get_lazy(opts, :specs, fn -> specs(root) end)
        ),
      test_command: test_command(files),
      gates: gates(files, Keyword.get(opts, :planner, planner(root)))
    }
  end

  @doc """
  The contexts `context` may name: `:l1` contexts of lower rank for a ranked
  `:l1` context, every other `:l1` for an unranked one, every `:l1` and `:l2`
  for `:l2`, and every other context for `:l3`.
  """
  @spec callees(String.t(), map()) :: [String.t()]
  def callees(context, declaration) do
    entry = declaration[context]
    others = Map.delete(declaration, context)

    others
    |> Enum.filter(fn {_name, other} -> may_call?(entry, other) end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  defp may_call?(entry, other) do
    case {entry[:layer], other[:layer], entry[:rank]} do
      {:l1, :l1, rank} when is_integer(rank) ->
        is_integer(other[:rank]) and other[:rank] < rank

      {:l1, :l1, _unranked} ->
        true

      {:l1, _, _} ->
        false

      {:l2, layer, _} ->
        layer in [:l1, :l2]

      {:l3, _, _} ->
        true
    end
  end

  defp app_modules do
    for app <- [:axonn, :axonn_platform, :axonn_model_access],
        :ok == Application.ensure_loaded(app),
        {:ok, modules} = :application.get_key(app, :modules),
        module <- modules,
        do: module
  end

  defp owned_by(modules, context, names),
    do: Enum.filter(modules, &(Ops.ContextExports.owner(&1, names) == context))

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

  defp domain?(module), do: Code.ensure_loaded?(module) and Spark.Dsl.is?(module, Ash.Domain)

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

  defp specs(root) do
    for path <- root |> Path.join("openspec/specs/*/spec.md") |> Path.wildcard() |> Enum.sort(),
        do: {path |> Path.dirname() |> Path.basename(), File.read!(path)}
  end

  @doc "The tracked-looking files of `context` under `root`: its lib and test trees."
  @spec files(Path.t(), String.t(), [String.t()]) :: [String.t()]
  def files(root, "Axonn", names) do
    dirs = Enum.map(names, &Macro.underscore/1)

    lib =
      for {app, lib} <- @trees,
          path <- Path.wildcard(Path.join([root, lib, "*.ex"])),
          Path.basename(path, ".ex") not in dirs,
          do: {app, Path.relative_to(path, root)}

    tests =
      for {app, path} <- lib,
          test = Path.join([app, "test/axonn", Path.basename(path, ".ex") <> "_test.exs"]),
          File.exists?(Path.join(root, test)),
          do: test

    Enum.map(lib, &elem(&1, 1)) ++ tests
  end

  def files(root, context, _names) do
    dir = Macro.underscore(context)

    @trees
    |> Enum.flat_map(fn {app, lib} ->
      tests = Path.join(app, "test/axonn")

      [Path.join(lib, dir), Path.join(tests, dir)]
      |> Enum.flat_map(&Path.wildcard(Path.join([root, &1, "**/*.{ex,exs}"])))
      |> Enum.concat(Path.wildcard(Path.join([root, lib, dir <> ".ex"])))
      |> Enum.concat(Path.wildcard(Path.join([root, tests, dir <> "_test.exs"])))
    end)
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.sort()
  end

  defp test_command(files) do
    commands =
      for {app, _lib} <- @trees,
          tests =
            files
            |> Enum.filter(&String.starts_with?(&1, app <> "/test/axonn/"))
            |> Enum.map(&String.replace_prefix(&1, app <> "/", ""))
            |> Enum.map(&test_target/1)
            |> Enum.uniq(),
          tests != [],
          do: "(cd #{app} && mix test " <> Enum.join(tests, " ") <> ")"

    if commands != [], do: Enum.join(commands, "; ")
  end

  defp test_target("test/axonn/" <> rest = path) do
    case Path.split(rest) do
      [_file] -> path
      [dir | _] -> "test/axonn/" <> dir
    end
  end

  @doc "The `precommit` steps whose scope covers `files`, or that run whole, with their fixes."
  def gates(files, planner) do
    for step <- Ops.Gates.list(:precommit),
        step.scope == nil or planner.(step.scope, files) != :skip do
      %{
        step: step.name,
        scope: if(step.scope, do: "diff", else: "whole"),
        fix: Ops.Gates.fix_text(step.fix)
      }
    end
  end

  defp planner(root) do
    fn scope, paths ->
      Module.concat([Axonn, DiffScope]).plan(scope, paths, &File.read(Path.join(root, &1)))
    end
  end

  @doc "The brief as text."
  @spec to_text(t()) :: String.t()
  def to_text(brief) do
    rank = if brief.rank, do: ", rank #{brief.rank}", else: ""

    """
    #{brief.context}: layer #{brief.layer}#{rank}
    May call: #{list(brief.callees)}
    Exports: #{list(brief.exports)}

    Domains:
    #{domains_text(brief.domains)}
    Requirements naming its modules: #{list(brief.requirements)}

    Tests: #{brief.test_command || "none under #{@tests} or packages/*/test/axonn"}

    precommit steps on its files:
    #{Enum.map_join(brief.gates, "\n", &"  #{&1.step} (#{&1.scope}): #{&1.fix}")}
    """
  end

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

  @doc "The brief as JSON."
  @spec to_json(t()) :: String.t()
  def to_json(brief), do: JSON.encode!(brief)
end
