defmodule Mix.Tasks.LagrangeTestKit.Fold do
  use Boundary, classify_to: LagrangeTestKit

  @shortdoc "Lists the test helpers that belong in a kit"
  @moduledoc """
  Lists the fold candidates of a product's tests (`testing/FR-1622`):

    * a function of `test/support` that two or more test files call;
    * a body that two or more test files repeat, its AST equal with variable names and literals
      blanked;
    * a helper whose body, so blanked, is the body of a kit function. The row names that function.

  Each row names the helper, its files and the kit function when there is one.

      mix lagrange_test_kit.fold

  `--support` is the glob of support files (default `test/support/**/*.ex`) and `--tests` the glob
  of test files (default `test/**/*_test.exs`).
  """
  @moduledoc tier: :public

  use Mix.Task

  # A body of fewer nodes than this is a one-liner, not a fold candidate.
  @min_nodes 8

  @doc "Prints the candidates."
  @impl true
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: [support: :string, tests: :string])
    support = Path.wildcard(opts[:support] || "test/support/**/*.ex")
    tests = Path.wildcard(opts[:tests] || "test/**/*_test.exs")
    rows = candidates(support, tests, kit_functions())

    if rows == [] do
      Mix.shell().info("fold: no candidates")
    else
      for row <- rows, do: Mix.shell().info(format(row))
      Mix.shell().info("fold: #{length(rows)} candidates (check: mix lagrange_test_kit.fold)")
    end
  end

  @type fun :: %{name: String.t(), arity: non_neg_integer(), body: term(), file: Path.t()}

  @doc false
  @spec candidates([Path.t()], [Path.t()], [fun()]) :: [map()]
  def candidates(support_files, test_files, kit) do
    support = Enum.flat_map(support_files, &defs(&1, true))
    tests = Enum.flat_map(test_files, &defs(&1, false))
    called = calls(test_files)

    shared =
      for fun <- support,
          files = Map.get(called, {fun.name, fun.arity}, []),
          length(files) >= 2,
          do: row(fun, files, kit)

    repeated =
      (support ++ tests)
      |> Enum.filter(&(nodes(&1.body) >= @min_nodes))
      |> Enum.group_by(& &1.body)
      |> Enum.flat_map(fn {_body, funs} ->
        files = funs |> Enum.map(& &1.file) |> Enum.uniq()
        test_files = Enum.filter(files, &(&1 in test_files))

        if length(test_files) >= 2 and not Enum.any?(shared, &(&1.name == hd(funs).name)),
          do: [row(hd(funs), files, kit)],
          else: []
      end)

    kit_rows =
      for fun <- support ++ tests,
          nodes(fun.body) >= @min_nodes,
          not Enum.any?(shared ++ repeated, &(&1.name == label(fun))),
          match = kit_match(fun, kit),
          do: %{name: label(fun), files: [fun.file], kit: match}

    Enum.sort_by(shared ++ repeated ++ kit_rows, & &1.name)
  end

  defp row(fun, files, kit),
    do: %{name: label(fun), files: Enum.sort(files), kit: kit_match(fun, kit)}

  defp label(fun), do: "#{fun.name}/#{fun.arity}"

  defp kit_match(fun, kit) do
    case Enum.find(kit, &(&1.body == fun.body)) do
      nil -> nil
      match -> "#{match.module}.#{match.name}/#{match.arity}"
    end
  end

  defp format(%{name: name, files: files, kit: kit}) do
    base = "#{name}  #{Enum.join(files, ", ")}"
    if kit, do: "#{base}  = #{kit}", else: base
  end

  # Every function the kit's own sources define, bodies normalized.
  defp kit_functions do
    {:ok, modules} = :application.get_key(:lagrange_test_kit, :modules)

    for module <- modules,
        source = module.module_info(:compile)[:source],
        source = to_string(source),
        File.regular?(source),
        fun <- defs(source, true),
        do: Map.put(fun, :module, fun.module)
  end

  # The functions a file defines: name, arity, normalized body, the module that holds it.
  defp defs(file, _support?) do
    case Code.string_to_quoted(File.read!(file), file: file) do
      {:ok, ast} -> collect(ast, file)
      _ -> []
    end
  end

  defp collect(ast, file) do
    {_, found} =
      Macro.prewalk(ast, {nil, []}, fn
        {:defmodule, _, [{:__aliases__, _, parts}, _]} = node, {_, acc} ->
          {node, {Module.concat(parts), acc}}

        {kind, _, [head, [do: body]]} = node, {module, acc} when kind in [:def, :defp] ->
          {name, args} = head_of(head)

          fun = %{
            name: to_string(name),
            arity: length(args),
            body: normalize(body),
            file: file,
            module: module && inspect(module)
          }

          {node, {module, [fun | acc]}}

        node, state ->
          {node, state}
      end)

    found |> elem(1) |> Enum.reverse()
  end

  defp head_of({:when, _, [head | _]}), do: head_of(head)
  defp head_of({name, _, args}) when is_list(args), do: {name, args}
  defp head_of({name, _, _}), do: {name, []}

  # Variable names and literals blanked, metadata dropped.
  defp normalize(ast) do
    Macro.prewalk(ast, fn
      {name, _meta, ctx} when is_atom(name) and is_atom(ctx) -> {:var, [], nil}
      {form, _meta, args} -> {form, [], args}
      literal when is_binary(literal) or is_number(literal) -> :literal
      node -> node
    end)
  end

  defp nodes(ast) do
    {_, count} = Macro.prewalk(ast, 0, fn node, acc -> {node, acc + 1} end)
    count
  end

  # `{name, arity}` to the test files that call a function so named, local or remote.
  defp calls(test_files) do
    for file <- test_files,
        {:ok, ast} <- [Code.string_to_quoted(File.read!(file))],
        key <- call_keys(ast),
        reduce: %{} do
      acc -> Map.update(acc, key, [file], &Enum.uniq([file | &1]))
    end
  end

  defp call_keys(ast) do
    {_, keys} =
      Macro.prewalk(ast, [], fn
        {{:., _, [_mod, name]}, _, args} = node, acc when is_atom(name) and is_list(args) ->
          {node, [{to_string(name), length(args)} | acc]}

        {name, _, args} = node, acc when is_atom(name) and is_list(args) ->
          {node, [{to_string(name), length(args)} | acc]}

        node, acc ->
          {node, acc}
      end)

    keys
  end
end
