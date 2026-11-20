defmodule Gatehouse.Registries.Source do
  @moduledoc """
  The facts the registry adapters read from one source file, parsed without
  compiling it (`testing/FR-307`): the modules it defines, its remote calls
  and its `use`, `queue`, `describe` and `config` calls with their literal
  arguments, aliases resolved, and each `queues:` keyword list or `queues/0`
  function body.
  A non-literal argument reads as `:"$dynamic"`.
  """

  alias Gatehouse.SourceCache

  @dynamic :"$dynamic"
  @locals [:use, :queue, :describe, :config]

  @type call :: {scope :: module() | nil, module() | nil, atom(), [term()], pos_integer()}
  @type facts :: %{modules: [module()], calls: [call()], queues: [{[atom()], pos_integer()}]}

  @doc "The marker a non-literal argument reads as."
  def dynamic, do: @dynamic

  @doc "Each file the globs match under `root`, relative to it, with its facts."
  @spec files(Path.t(), [String.t()]) :: [{String.t(), facts()}]
  def files(root, globs) do
    for glob <- List.wrap(globs),
        path <- Gatehouse.SourceRules.walk(root, glob),
        File.regular?(path),
        uniq: true,
        do:
          {Path.relative_to(path, root),
           SourceCache.fetch(__MODULE__, :facts, path, &facts/1, portable: true)}
  end

  @doc "The facts of `source`; empty when it does not parse."
  @spec facts(String.t()) :: facts()
  def facts(source) do
    empty = %{modules: [], calls: [], queues: []}

    case Code.string_to_quoted(source, emit_warnings: false) do
      {:ok, ast} ->
        ast
        |> walk(%{scope: nil, aliases: %{}, line: nil}, empty)
        |> Map.new(fn {k, v} -> {k, Enum.reverse(v)} end)

      {:error, _} ->
        empty
    end
  end

  defp walk({:defmodule, _, [name, [{_, body}]]}, ctx, facts) do
    module = resolve(name, ctx)
    facts = %{facts | modules: [module | facts.modules]}
    walk(body, %{ctx | scope: module, aliases: module_aliases(body, ctx)}, facts)
  end

  defp walk({:|>, _, [left, {call, meta, args}]}, ctx, facts) when is_list(args),
    do: walk({call, meta, [left | args]}, ctx, facts)

  defp walk({{:., _, [target, fun]}, meta, args} = node, ctx, facts)
       when is_atom(fun) and fun != :{} and is_list(args) do
    ctx = at(ctx, meta)

    facts =
      case callee(target, ctx) do
        nil -> facts
        module -> record(facts, {ctx.scope, module, fun, literals(args, ctx), ctx.line})
      end

    children(node, ctx, facts)
  end

  defp walk({fun, meta, args} = node, ctx, facts) when fun in @locals and is_list(args) do
    ctx = at(ctx, meta)
    children(node, ctx, record(facts, {ctx.scope, nil, fun, literals(args, ctx), ctx.line}))
  end

  defp walk({:def, meta, [{:queues, _, args}, [{:do, body}]]}, ctx, facts)
       when args in [nil, []],
       do: walk({:queues, body}, at(ctx, meta), facts)

  defp walk({:queues, value} = node, ctx, facts) do
    facts =
      case literal(value, ctx) do
        [{name, _} | _] = queues when is_atom(name) ->
          if Enum.all?(queues, &match?({name, _} when is_atom(name) and name != @dynamic, &1)),
            do: %{facts | queues: [{Keyword.keys(queues), ctx.line} | facts.queues]},
            else: facts

        _ ->
          facts
      end

    children(node, ctx, facts)
  end

  defp walk(node, ctx, facts), do: children(node, ctx, facts)

  defp children({form, meta, args}, ctx, facts) when is_list(args) do
    ctx = at(ctx, meta)
    Enum.reduce([form | args], facts, &walk(&1, ctx, &2))
  end

  defp children({left, right}, ctx, facts), do: walk(right, ctx, walk(left, ctx, facts))

  defp children(list, ctx, facts) when is_list(list),
    do: Enum.reduce(list, facts, &walk(&1, ctx, &2))

  defp children(_leaf, _ctx, facts), do: facts

  defp record(facts, call), do: %{facts | calls: [call | facts.calls]}

  defp at(ctx, meta) when is_list(meta), do: %{ctx | line: meta[:line] || ctx.line}
  defp at(ctx, _meta), do: ctx

  defp callee({:__aliases__, _, _} = name, ctx), do: resolve(name, ctx)
  defp callee({:__MODULE__, _, context}, ctx) when is_atom(context), do: ctx.scope
  defp callee(module, _ctx) when is_atom(module), do: module
  defp callee(_target, _ctx), do: nil

  defp resolve({:__aliases__, _, [{:__MODULE__, _, _} | rest]}, ctx),
    do: Module.concat([ctx.scope | rest])

  defp resolve({:__aliases__, _, [head | rest]}, ctx) when is_atom(head),
    do: Module.concat([Map.get(ctx.aliases, Atom.to_string(head), head) | rest])

  defp resolve(name, _ctx) when is_atom(name), do: name
  defp resolve(_name, _ctx), do: @dynamic

  defp module_aliases(body, ctx) do
    body
    |> statements()
    |> Enum.reduce(ctx.aliases, fn
      {:alias, _, [{{:., _, [base, :{}]}, _, names}]}, acc ->
        base = resolve(base, %{ctx | aliases: acc})
        Enum.reduce(names, acc, &put_alias(&2, Module.concat([base | parts(&1)])))

      {:alias, _, [name, [as: {:__aliases__, _, [as]}]]}, acc ->
        Map.put(acc, Atom.to_string(as), resolve(name, %{ctx | aliases: acc}))

      {:alias, _, [{:__aliases__, _, _} = name]}, acc ->
        put_alias(acc, resolve(name, %{ctx | aliases: acc}))

      _, acc ->
        acc
    end)
  end

  defp put_alias(aliases, module) do
    case Atom.to_string(module) do
      "Elixir." <> name -> Map.put(aliases, name |> String.split(".") |> List.last(), module)
      _ -> aliases
    end
  end

  defp parts({:__aliases__, _, parts}), do: parts
  defp parts(_), do: []

  defp statements({:__block__, _, statements}), do: statements
  defp statements(statement), do: [statement]

  defp literals(args, ctx), do: Enum.map(args, &literal(&1, ctx))

  defp literal({:__aliases__, _, _} = name, ctx), do: resolve(name, ctx)
  defp literal({:__MODULE__, _, context}, ctx) when is_atom(context), do: ctx.scope
  defp literal({:__block__, _, [value]}, ctx), do: literal(value, ctx)
  defp literal({left, right}, ctx), do: {literal(left, ctx), literal(right, ctx)}
  defp literal(list, ctx) when is_list(list), do: Enum.map(list, &literal(&1, ctx))

  defp literal(value, _ctx) when is_atom(value) or is_number(value) or is_binary(value),
    do: value

  defp literal(_value, _ctx), do: @dynamic
end
