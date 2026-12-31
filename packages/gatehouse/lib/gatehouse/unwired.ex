defmodule Gatehouse.Unwired do
  @moduledoc """
  The modules of `lib/` that only tests reach, counted against a ceiling
  that only falls (`verification/FR-12281`).

  A module counts when the bytecode of no other `lib/` module calls it or
  names it as a value. Not counted: a Mix task, the `Application` module, a
  protocol implementation, a module that defines a macro, whose use leaves no
  trace in the caller, and one the product finds in another way, listed under
  `discovery:`.

  The `unwired:` section of `.gatehouse.exs`: `projects:` (globs of the
  project directories; the project itself by default), `discovery:` (a glob
  of source paths as a string, or an atom: a behaviour the module declares or
  an attribute it persists) and `ceiling:` (the file of the number,
  `"test_only_modules.ceiling"`; a missing one reads 0). A product runs it as
  `Gatehouse.Steps.step({:unwired, Gatehouse.Unwired})` after its compile.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.CodeLinks.Bytecode
  alias Gatehouse.{Base, CompiledApps, Config, Finding, Glob}

  @defaults [projects: [], discovery: [], ceiling: "test_only_modules.ceiling"]

  @impl true
  def findings(root), do: check(root, CompiledApps.list(root, settings(root)[:projects]))

  @doc "The findings over the compiled `apps` of the project at `root`."
  @spec check(Path.t(), [CompiledApps.app()]) :: [Finding.t()]
  def check(root, apps) do
    settings = settings(root)
    ceiling = ceiling(Path.join(root, settings[:ceiling]))

    case for(app <- apps, beam <- app.beams, entry = entry(root, app, beam), do: entry) do
      [] ->
        [%Finding{message: "read 0 compiled modules (`unwired: [projects:]`)", advisory: true}]

      entries ->
        unwired = unwired(entries, settings[:discovery])
        if length(unwired) > ceiling, do: [over(root, settings, unwired, ceiling)], else: []
    end
  end

  # A module of `lib/`, or nil: a test support module is no caller.
  defp entry(root, app, beam) do
    with %{} = map <- beam |> File.read!() |> Bytecode.read(),
         "lib/" <> _ = file <- source(map, Path.expand(app.dir, root)) do
      %{
        module: map.module,
        file: app.dir |> Path.join(file) |> String.replace_prefix("./", ""),
        attributes: map.attributes,
        defines: for({name, kind, _meta, _clauses} <- map.definitions, do: {name, kind}),
        names: map.module |> Bytecode.found(map) |> Enum.flat_map(&named/1)
      }
    else
      _ -> nil
    end
  end

  defp source(map, dir) do
    case Path.relative_to(map.file, dir) do
      "/" <> _ -> map.relative_file
      file -> file
    end
  end

  defp named({kind, _from, {module, _name, _arity}, _line}) when kind in [:call, :tuple],
    do: [module]

  defp named({:literal, _from, module}), do: [module]
  defp named({:checked, _from, found}), do: Enum.flat_map(found, &named/1)
  defp named(_item), do: []

  defp unwired(entries, discovery) do
    reached = for e <- entries, name <- e.names, name != e.module, into: MapSet.new(), do: name

    for e <- entries,
        e.module not in reached,
        not String.starts_with?(inspect(e.module), "Mix.Tasks."),
        not Enum.any?(e.defines, &match?({_, :defmacro}, &1)),
        not List.keymember?(e.defines, {:__impl__, 1}, 0),
        not Enum.any?([Application | discovery], &discovers?(&1, e)),
        do: e
  end

  defp discovers?(glob, entry) when is_binary(glob), do: Glob.match?(glob, entry.file)

  defp discovers?(name, entry),
    do: Enum.any?(entry.attributes, &(elem(&1, 0) == name or &1 == {:behaviour, name}))

  # The modules this branch touched come first: the new one is among them.
  defp over(root, settings, unwired, ceiling) do
    changed =
      case Base.changes(root, Base.ref(root)) do
        {:ok, changes} -> MapSet.new(changes, &elem(&1, 1))
        {:error, _no_base} -> MapSet.new()
      end

    names =
      unwired
      |> Enum.sort_by(&{&1.file not in changed, &1.file, &1.module})
      |> Enum.map_join(", ", &"#{inspect(&1.module)} (#{&1.file})")

    %Finding{
      rule: "unwired",
      file: settings[:ceiling],
      message:
        "#{length(unwired)} modules only tests reach, above the ceiling #{ceiling}, those this " <>
          "branch changed first: #{names}; call the new one, remove it, or name its place in " <>
          "`unwired: [discovery:]`"
    }
  end

  defp ceiling(path) do
    with {:ok, text} <- File.read(path), {count, _rest} <- Integer.parse(String.trim(text)) do
      count
    else
      _ -> 0
    end
  end

  defp settings(root), do: :unwired |> Config.section(root) |> Keyword.validate!(@defaults)
end
