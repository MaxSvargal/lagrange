defmodule Lagrange.Engine.Atlas.Reads do
  @moduledoc """
  The stage-input paths a role's source reads, found in its syntax tree,
  to hold `reads/0` to the code (`agents/FR-278`). A `# reads: a.b`
  comment declares an access the tree cannot show.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Pipeline

  @doc "The paths `source` reads, sorted and unique."
  @spec found(String.t(), [String.t()]) :: [String.t()]
  def found(source, roots \\ roots()) when is_binary(source) do
    ast = Code.string_to_quoted!(source)
    roots = MapSet.new(roots)

    {_ast, paths} = Macro.prewalk(ast, [], &collect(&1, &2, roots))

    (paths ++ commented(source))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "The paths a role reads across its source files."
  @spec found_in([Path.t()]) :: [String.t()]
  def found_in(paths) do
    paths
    |> Enum.flat_map(&found(File.read!(&1)))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc """
  The source files of role `module`: its own file and the files of the
  directory beside it named after it (`coder.ex` and `coder/*.ex`).
  """
  @spec sources(module()) :: [Path.t()]
  def sources(module) do
    file = module.module_info(:compile) |> Keyword.fetch!(:source) |> to_string()
    [file | Path.wildcard(Path.join(Path.rootname(file), "*.ex"))]
  end

  @doc """
  The difference between what `module` declares and what its source reads:
  `{:ok, paths}` when they agree, otherwise the undeclared reads and the
  declared paths nothing reads.
  """
  @spec check(module(), [Path.t()] | nil) ::
          {:ok, [String.t()]} | {:error, %{undeclared: [String.t()], unread: [String.t()]}}
  def check(module, files \\ nil) do
    found = found_in(files || sources(module))
    declared = Enum.sort(Enum.uniq(module.reads()))

    case {found -- declared, declared -- found} do
      {[], []} -> {:ok, found}
      {undeclared, unread} -> {:error, %{undeclared: undeclared, unread: unread}}
    end
  end

  @doc """
  The output keys the clauses of `fun` in `source` match under `output:`
  (`%{output: %{"hosts" => _}}`), sorted and unique: what a stage hook reads
  of the stage's reply (`agents/FR-295`).
  """
  @spec output_matched(String.t(), atom()) :: [String.t()]
  def output_matched(source, fun) when is_binary(source) and is_atom(fun) do
    {_ast, keys} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {kind, _meta, [head | _rest]} = node, acc when kind in [:def, :defp] ->
          if head_name(head) == fun,
            do: {node, acc ++ output_keys(args_of(head))},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    keys |> Enum.uniq() |> Enum.sort()
  end

  defp head_name({:when, _, [head | _guards]}), do: head_name(head)
  defp head_name({name, _, _args}) when is_atom(name), do: name
  defp head_name(_head), do: nil

  defp output_keys(args) do
    {_ast, keys} =
      Macro.prewalk(args, [], fn
        {:%{}, _, pairs} = node, acc when is_list(pairs) ->
          case List.keyfind(pairs, :output, 0) do
            {:output, pattern} -> {node, acc ++ map_keys(pattern)}
            nil -> {node, acc}
          end

        node, acc ->
          {node, acc}
      end)

    keys
  end

  defp map_keys({:%{}, _, inner}), do: for({k, _} <- inner, is_binary(k), do: k)
  defp map_keys({:=, _, [left, right]}), do: map_keys(left) ++ map_keys(right)
  defp map_keys(_pattern), do: []

  @doc "The input roots a read must start at."
  @spec roots() :: [String.t()]
  def roots, do: Enum.map(Pipeline.carried(), & &1.key)

  defp collect({kind, _meta, [head | _rest]} = node, acc, roots)
       when kind in [:def, :defp] do
    {node, acc ++ patterns(args_of(head), roots)}
  end

  defp collect({:->, _meta, [left, _body]} = node, acc, roots),
    do: {node, acc ++ patterns(left, roots)}

  defp collect({op, _meta, [left, _right]} = node, acc, roots) when op in [:<-, :=],
    do: {node, acc ++ patterns(left, roots)}

  defp collect({{:., _, [Access, :get]}, _, [_on, key]} = node, acc, _roots)
       when is_binary(key) do
    case access_path(node) do
      {:ok, path} -> {nil, [path | acc]}
      :error -> {node, acc}
    end
  end

  defp collect({:get_in, _, [{:input, _, ctx}, keys]} = node, acc, _roots)
       when is_atom(ctx) and is_list(keys) do
    if Enum.all?(keys, &is_binary/1), do: {nil, [Enum.join(keys, ".") | acc]}, else: {node, acc}
  end

  defp collect(
         {{:., _, [{:__aliases__, _, [:Map]}, :get]}, _, [{:input, _, ctx}, key | _]},
         acc,
         _roots
       )
       when is_atom(ctx) and is_binary(key),
       do: {nil, [key | acc]}

  defp collect({reader, _, [_arg]} = node, acc, _roots) when reader in [:objective, :constraints],
    do: {node, [to_string(reader) | acc]}

  defp collect({{:., _, [_module, reader]}, _, [_arg]} = node, acc, _roots)
       when reader in [:objective, :constraints],
       do: {node, [to_string(reader) | acc]}

  defp collect(node, acc, _roots), do: {node, acc}

  defp args_of({:when, _, [head | _guards]}), do: args_of(head)
  defp args_of({_name, _, args}) when is_list(args), do: args
  defp args_of(_head), do: []

  defp patterns({:%{}, _, pairs}, roots) do
    rooted =
      for {key, value} <- pairs,
          is_binary(key),
          MapSet.member?(roots, key),
          path <- leaves(value, [key]),
          do: path

    if rooted == [], do: Enum.flat_map(pairs, &patterns(&1, roots)), else: rooted
  end

  defp patterns({left, _meta, args}, roots) when is_list(args),
    do: patterns(left, roots) ++ Enum.flat_map(args, &patterns(&1, roots))

  defp patterns({left, right}, roots), do: patterns(left, roots) ++ patterns(right, roots)
  defp patterns(list, roots) when is_list(list), do: Enum.flat_map(list, &patterns(&1, roots))
  defp patterns(_leaf, _roots), do: []

  defp leaves({:%{}, _, pairs}, path) do
    case for({key, value} <- pairs, is_binary(key), do: {key, value}) do
      [] -> [Enum.join(Enum.reverse(path), ".")]
      keyed -> Enum.flat_map(keyed, fn {key, value} -> leaves(value, [key | path]) end)
    end
  end

  defp leaves({:=, _, [left, right]}, path) do
    case {left, right} do
      {{:%{}, _, _}, _} -> leaves(left, path)
      {_, {:%{}, _, _}} -> leaves(right, path)
      _ -> [Enum.join(Enum.reverse(path), ".")]
    end
  end

  defp leaves(_value, path), do: [Enum.join(Enum.reverse(path), ".")]

  defp access_path({{:., _, [Access, :get]}, _, [on, key]}) when is_binary(key) do
    case on do
      {:input, _, ctx} when is_atom(ctx) -> {:ok, key}
      inner -> with {:ok, path} <- access_path(inner), do: {:ok, path <> "." <> key}
    end
  end

  defp access_path(_node), do: :error

  defp commented(source) do
    for [paths] <- Regex.scan(~r/#\s*reads:\s*([\w.,\s]+?)\s*$/m, source, capture: :all_but_first),
        path <- String.split(paths, ~r/[,\s]+/, trim: true),
        do: path
  end
end
