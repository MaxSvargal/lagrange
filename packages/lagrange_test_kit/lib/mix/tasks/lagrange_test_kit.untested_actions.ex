defmodule Mix.Tasks.LagrangeTestKit.UntestedActions do
  use Boundary, classify_to: LagrangeTestKit
  @shortdoc "Counts the project's write actions no test calls, failing over a ceiling"

  @moduledoc """
  Every code-interface function of a domain an app of the project names in
  its `ash_domains`, whose action creates, updates, destroys or runs a
  generic action, has a caller in a test (`testing/FR-077`,
  `verification/FR-1075`). The functions are read from the domains' code
  interfaces; a function counts as called when a file under an app's
  `test/` calls it on the module that defines it, bang form included.

      mix lagrange_test_kit.untested_actions [--ceiling <file>]

  With `--ceiling` a count over the number the file holds fails; with none
  the count and each uncalled function are printed and pass.
  """
  use Mix.Task

  @requirements ["app.config"]

  @writes [:create, :update, :destroy, :action]

  @type interface :: %{module: module(), function: atom(), action: atom(), type: atom()}

  @impl Mix.Task
  def run(args) do
    apps = Mix.Project.apps_paths() || %{Mix.Project.config()[:app] => "."}

    {opts, _rest} = OptionParser.parse!(args, strict: [ceiling: :string])

    domains =
      apps
      |> Map.keys()
      |> Enum.sort()
      |> Enum.flat_map(fn app ->
        _loaded = Application.load(app)
        LagrangeTestKit.Config.get_env(app, :ash_domains, [])
      end)
      |> Enum.uniq()

    untested = untested(interfaces(domains), calls(Map.values(apps)))
    count = length(untested)
    lines = Enum.map_join(untested, "", &("\n  " <> describe(&1)))

    case ceiling(opts[:ceiling]) do
      ceiling when is_integer(ceiling) and count > ceiling ->
        Mix.raise(
          "untested_actions: #{count} write actions no test calls exceed the ceiling " <>
            "#{ceiling} in #{opts[:ceiling]}\nFix: write a test that calls one through its " <>
            "code interface and asserts its outcome:" <> lines
        )

      ceiling ->
        Mix.shell().info(
          "untested_actions: #{count}#{if ceiling, do: "/#{ceiling}"} write actions untested" <>
            lines
        )
    end
  end

  defp interfaces(domains) do
    for domain <- domains,
        reference <- Ash.Domain.Info.resource_references(domain),
        {module, interface} <-
          Enum.map(reference.definitions, &{domain, &1}) ++
            Enum.map(Ash.Resource.Info.interfaces(reference.resource), &{reference.resource, &1}),
        match?(%Ash.Resource.Interface{}, interface),
        action = Ash.Resource.Info.action(reference.resource, interface.action || interface.name),
        action != nil and action.type in @writes,
        uniq: true,
        do: %{module: module, function: interface.name, action: action.name, type: action.type}
  end

  defp calls(paths) do
    paths
    |> Enum.flat_map(
      &Path.wildcard(
        if &1 == ".", do: "test/**/*.{ex,exs}", else: Path.join(&1, "test/**/*.{ex,exs}")
      )
    )
    |> Task.async_stream(&file_calls/1, ordered: false, timeout: :infinity)
    |> Enum.reduce(MapSet.new(), fn {:ok, calls}, acc -> MapSet.union(acc, calls) end)
  end

  defp untested(interfaces, calls) do
    interfaces
    |> Enum.reject(&MapSet.member?(calls, "#{inspect(&1.module)}.#{&1.function}"))
    |> Enum.sort_by(&{inspect(&1.module), &1.function})
  end

  defp describe(i), do: "#{inspect(i.module)}.#{i.function} (#{i.type} :#{i.action})"

  defp file_calls(path) do
    with {:ok, source} <- File.read(path),
         {:ok, ast} <- Code.string_to_quoted(source, columns: false) do
      aliases = aliases(ast)

      {_, found} =
        Macro.prewalk(ast, MapSet.new(), fn
          {{:., _, [{:__aliases__, _, _} = module, fun]}, _, args} = node, acc
          when is_atom(fun) and is_list(args) ->
            case expand(module, aliases) do
              nil -> {node, acc}
              name -> {node, MapSet.put(acc, "#{name}.#{unbang(fun)}")}
            end

          node, acc ->
            {node, acc}
        end)

      found
    else
      _ -> MapSet.new()
    end
  end

  defp unbang(fun), do: fun |> Atom.to_string() |> String.trim_trailing("!")

  defp aliases(ast) do
    {_, found} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, suffixes} | _]} = node, acc ->
          acc =
            Enum.reduce(suffixes, acc, fn
              {:__aliases__, _, parts}, acc -> Map.put(acc, List.last(parts), base ++ parts)
              _, acc -> acc
            end)

          {node, acc}

        {:alias, _, [{:__aliases__, _, parts} | rest]} = node, acc ->
          as =
            case rest do
              [[as: {:__aliases__, _, [as]}]] -> as
              _ -> List.last(parts)
            end

          {node, Map.put(acc, as, parts)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp expand({:__aliases__, _, [head | rest] = parts}, aliases) when is_atom(head) do
    full = Map.get(aliases, head, [head]) ++ rest
    if Enum.all?(parts ++ full, &is_atom/1), do: Enum.map_join(full, ".", &Atom.to_string/1)
  end

  defp expand(_other, _aliases), do: nil

  defp ceiling(nil), do: nil

  defp ceiling(path) do
    case File.read(path) do
      {:ok, text} ->
        text |> String.trim() |> String.to_integer()

      {:error, reason} ->
        Mix.raise("untested_actions: cannot read the ceiling #{path}: #{reason}")
    end
  end
end
