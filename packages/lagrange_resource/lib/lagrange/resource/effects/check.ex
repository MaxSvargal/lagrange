defmodule Lagrange.Resource.Effects.Check do
  @moduledoc """
  Reads the source of every change, validation, preparation and manual
  action, and reports each call to an external service made from one, and
  each enqueue or delivery made inside `after_transaction` (`platform/FR-023`).

  The modules come from `config :lagrange_resource, :effects_check`:
  `external:` and `after_commit:`, each a list of modules, `{module,
  function}` pairs, or `{:variable, name}` (alone or paired with a
  function) for a call on a variable of that name, a provider resolved at
  runtime.
  """
  @moduledoc tier: :internal

  @type finding :: %{file: String.t(), line: pos_integer(), call: String.t(), kind: atom()}

  @kinds [
    Ash.Resource.Change,
    Ash.Resource.Validation,
    Ash.Resource.Preparation,
    Ash.Resource.ManualCreate,
    Ash.Resource.ManualUpdate,
    Ash.Resource.ManualDestroy,
    Ash.Resource.Actions.Implementation
  ]

  @external [
    Req,
    Finch,
    Mint.HTTP,
    Tesla,
    HTTPoison,
    ExAws,
    Stripe,
    :httpc,
    {System, :cmd},
    {Swoosh.Mailer, :deliver},
    {Swoosh.Mailer, :deliver!}
  ]

  @after_commit [
    {Oban, :insert},
    {Oban, :insert!},
    {Oban, :insert_all}
  ]

  @doc "The findings in every `.ex` file under `root`, sorted by file and line."
  @spec scan(Path.t(), keyword()) :: [finding()]
  def scan(root, opts \\ []) do
    root
    |> Path.join("**/*.ex")
    |> Path.wildcard()
    |> Enum.sort()
    |> Enum.flat_map(fn path ->
      findings(File.read!(path), Path.relative_to(path, root), opts)
    end)
  end

  @doc "The findings in one file's `source`."
  @spec findings(String.t(), String.t(), keyword()) :: [finding()]
  def findings(source, file, opts \\ []) do
    rules = rules(opts)

    case Code.string_to_quoted(source, file: file) do
      {:ok, ast} ->
        ast
        |> modules()
        |> Enum.filter(&checked?/1)
        |> Enum.flat_map(&module_findings(&1, file, rules))
        |> Enum.sort_by(& &1.line)

      {:error, _reason} ->
        []
    end
  end

  defp rules(opts) do
    config = Lagrange.Config.get_env(:lagrange_resource, :effects_check, [])

    %{
      external: Keyword.get(opts, :external, Keyword.get(config, :external, []) ++ @external),
      after_commit:
        Keyword.get(opts, :after_commit, Keyword.get(config, :after_commit, []) ++ @after_commit)
    }
  end

  defp modules(ast) do
    {_ast, modules} =
      Macro.prewalk(ast, [], fn
        {:defmodule, _meta, [_name, [do: body]]} = node, acc -> {node, [body | acc]}
        node, acc -> {node, acc}
      end)

    Enum.reverse(modules)
  end

  defp checked?(body) do
    aliases = aliases(body)

    body
    |> statements()
    |> Enum.any?(fn
      {:use, _meta, [target | _opts]} -> resolve(target, aliases) in @kinds
      {:@, _, [{:behaviour, _, [target]}]} -> resolve(target, aliases) in @kinds
      _other -> false
    end)
  end

  defp module_findings(body, file, rules) do
    aliases = aliases(body)
    defs = definitions(body)
    late = late_functions(body, defs, aliases)

    defs
    |> Enum.flat_map(fn {name, clause} ->
      walk(clause, MapSet.member?(late, name), aliases, rules, [])
    end)
    |> Enum.uniq()
    |> Enum.map(fn {line, call, kind} -> %{file: file, line: line, call: call, kind: kind} end)
  end

  defp statements({:__block__, _meta, statements}), do: statements
  defp statements(statement), do: [statement]

  defp definitions(body) do
    for {kind, _meta, [head | rest]} <- statements(body), kind in [:def, :defp] do
      {name(head), rest}
    end
  end

  defp name({:when, _meta, [head | _guards]}), do: name(head)
  defp name({name, _meta, _args}) when is_atom(name), do: name
  defp name(_head), do: nil

  # Local functions that run after the commit: captured or called from an
  # `after_transaction` callback, or called from one that is.
  defp late_functions(body, defs, aliases) do
    names = defs |> Enum.map(&elem(&1, 0)) |> MapSet.new()

    {_ast, seeds} =
      Macro.prewalk(body, MapSet.new(), fn
        {{:., _, [target, :after_transaction]}, _meta, args} = node, acc ->
          if resolve(target, aliases) == Ash.Changeset,
            do: {node, MapSet.union(acc, local_calls(args, names))},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    spread(seeds, defs, names)
  end

  defp spread(late, defs, names) do
    grown =
      Enum.reduce(defs, late, fn {name, clause}, acc ->
        if MapSet.member?(late, name),
          do: MapSet.union(acc, local_calls(clause, names)),
          else: acc
      end)

    if MapSet.equal?(grown, late), do: late, else: spread(grown, defs, names)
  end

  defp local_calls(ast, names) do
    {_ast, found} =
      Macro.prewalk(ast, MapSet.new(), fn
        {:&, _, [{:/, _, [{name, _, context}, _arity]}]} = node, acc
        when is_atom(name) and is_atom(context) ->
          {node, put_local(acc, name, names)}

        {name, _meta, args} = node, acc when is_atom(name) and is_list(args) ->
          {node, put_local(acc, name, names)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp put_local(acc, name, names) do
    if MapSet.member?(names, name), do: MapSet.put(acc, name), else: acc
  end

  defp walk({{:., meta, [target, fun]}, _call_meta, args} = node, late?, aliases, rules, acc)
       when is_atom(fun) do
    module = subject(target, aliases)

    late? =
      late? or (module == Ash.Changeset and fun == :after_transaction)

    acc =
      cond do
        matches?(rules.external, module, fun) ->
          [{meta[:line], call(node), :external_call} | acc]

        late? and matches?(rules.after_commit, module, fun) ->
          [{meta[:line], call(node), :after_commit} | acc]

        true ->
          acc
      end

    walk(args, late?, aliases, rules, acc)
  end

  defp walk({left, _meta, right}, late?, aliases, rules, acc) do
    acc = walk(left, late?, aliases, rules, acc)
    walk(right, late?, aliases, rules, acc)
  end

  defp walk({left, right}, late?, aliases, rules, acc) do
    acc = walk(left, late?, aliases, rules, acc)
    walk(right, late?, aliases, rules, acc)
  end

  defp walk(list, late?, aliases, rules, acc) when is_list(list),
    do: Enum.reduce(list, acc, &walk(&1, late?, aliases, rules, &2))

  defp walk(_leaf, _late?, _aliases, _rules, acc), do: acc

  defp subject({name, _meta, context}, _aliases) when is_atom(name) and is_atom(context),
    do: {:variable, name}

  defp subject(target, aliases), do: resolve(target, aliases)

  defp matches?(rules, {:variable, _name} = variable, fun),
    do: variable in rules or {variable, fun} in rules

  defp matches?(rules, module, fun) when is_atom(module) and not is_nil(module) do
    Enum.any?(rules, fn
      {:variable, _name} -> false
      {{:variable, _name}, _fun} -> false
      {^module, ^fun} -> true
      {_module, _fun} -> false
      prefix -> module == prefix or within?(module, prefix)
    end)
  end

  defp matches?(_rules, _module, _fun), do: false

  defp within?(module, prefix) do
    String.starts_with?(Atom.to_string(module), Atom.to_string(prefix) <> ".")
  end

  defp call({{:., _, [target, fun]}, _meta, args}) do
    "#{Macro.to_string(target)}.#{fun}/#{length(args)}"
  end

  defp aliases(body) do
    body
    |> statements()
    |> Enum.flat_map(fn
      {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, children}]} ->
        for {:__aliases__, _, parts} <- children, do: {List.last(parts), base ++ parts}

      {:alias, _, [{:__aliases__, _, parts}, [as: {:__aliases__, _, [as]}]]} ->
        [{as, parts}]

      {:alias, _, [{:__aliases__, _, parts}]} ->
        [{List.last(parts), parts}]

      _other ->
        []
    end)
    |> Map.new()
  end

  defp resolve({:__aliases__, _, [first | rest]}, aliases) do
    case Map.fetch(aliases, first) do
      {:ok, parts} -> Module.concat(parts ++ rest)
      :error -> Module.concat([first | rest])
    end
  end

  defp resolve(module, _aliases) when is_atom(module), do: module
  defp resolve(_target, _aliases), do: nil
end
