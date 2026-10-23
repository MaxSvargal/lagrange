defmodule Gatehouse.Mutation.Operators do
  @moduledoc """
  The mutation operators over one function clause's quoted form
  (`verification/FR-022`). Each site in the clause's guard or body yields one
  variant of the whole clause; argument patterns are never touched.
  """

  @flips %{
    <: :<=,
    <=: :<,
    >: :>=,
    >=: :>,
    ==: :!=,
    !=: :==,
    ===: :!==,
    !==: :===
  }

  @arithmetic %{+: :-, -: :+, *: :/, /: :*}
  @booleans %{and: :or, or: :and, &&: :||, ||: :&&}

  @operators ~w(comparison arithmetic boolean guard default_return pipe_stage tag_swap literal branch)a

  def operators, do: @operators

  @doc """
  `[%{operator, line, from, to, clause}]` for one `def`/`defp` clause node,
  in walk order: guard first, then the body.
  """
  def variants({kind, meta, [head, body]}) when kind in [:def, :defp] and is_list(body) do
    line = meta[:line]
    rebuild_head = &{kind, meta, [&1, body]}
    rebuild_body = &{kind, meta, [head, &1]}

    guard_variants =
      case head do
        {:when, wmeta, [call, guard]} ->
          [site(:guard, wmeta[:line] || line, head, call, rebuild_head.(call))] ++
            for v <- sites(guard, wmeta[:line] || line, false),
                do: %{v | clause: rebuild_head.({:when, wmeta, [call, v.clause]})}

        _ ->
          []
      end

    default =
      case Keyword.fetch(body, :do) do
        {:ok, nil} ->
          []

        {:ok, value} ->
          [site(:default_return, line, value, nil, rebuild_body.(Keyword.put(body, :do, nil)))]

        :error ->
          []
      end

    body_variants =
      for {key, value} <- body,
          v <- sites(value, line, false),
          do: %{v | clause: rebuild_body.(Keyword.put(body, key, v.clause))}

    guard_variants ++ default ++ body_variants
  end

  def variants(_clause), do: []

  defp site(operator, line, from, to, clause),
    do: %{operator: operator, line: line, from: render(from), to: render(to), clause: clause}

  defp render(nil), do: "nil"

  defp render(ast),
    do: ast |> Macro.to_string() |> String.replace(~r/\s+/, " ") |> String.trim()

  defp sites({:&, _, [{:/, _, [_, arity]}]}, _line, _chain) when is_integer(arity), do: []
  defp sites({:&, _, [n]}, _line, _chain) when is_integer(n), do: []
  defp sites({:@, _, _}, _line, _chain), do: []
  defp sites({:quote, _, _}, _line, _chain), do: []
  defp sites({:__aliases__, _, _}, _line, _chain), do: []

  defp sites(node, line, in_chain) do
    line = line_of(node, line)

    local =
      for {operator, new} <- local(node, in_chain),
          do: site(operator, line, node, new, new)

    local ++ children(node, line)
  end

  defp children({:|>, meta, [left, right]}, line) do
    for(v <- sites(left, line, true), do: %{v | clause: {:|>, meta, [v.clause, right]}}) ++
      for v <- sites(right, line, false), do: %{v | clause: {:|>, meta, [left, v.clause]}}
  end

  defp children({form, meta, args}, line) when is_list(args) do
    form_variants =
      if is_atom(form),
        do: [],
        else: for(v <- sites(form, line, false), do: %{v | clause: {v.clause, meta, args}})

    form_variants ++
      for {arg, i} <- Enum.with_index(args),
          v <- sites(arg, line, false),
          do: %{v | clause: {form, meta, List.replace_at(args, i, v.clause)}}
  end

  defp children({left, right}, line) do
    for(v <- sites(left, line, false), do: %{v | clause: {v.clause, right}}) ++
      for v <- sites(right, line, false), do: %{v | clause: {left, v.clause}}
  end

  defp children(list, line) when is_list(list) do
    for {item, i} <- Enum.with_index(list),
        v <- sites(item, line, false),
        do: %{v | clause: List.replace_at(list, i, v.clause)}
  end

  defp children(_leaf, _line), do: []

  defp line_of({_, meta, _}, line) when is_list(meta), do: Keyword.get(meta, :line, line)
  defp line_of(_node, line), do: line

  defp local({op, meta, [l, r]}, _chain) when is_map_key(@flips, op),
    do: [comparison: {Map.fetch!(@flips, op), meta, [l, r]}]

  defp local({op, meta, [l, r]}, _chain) when is_map_key(@arithmetic, op),
    do: [arithmetic: {Map.fetch!(@arithmetic, op), meta, [l, r]}]

  defp local(true, _chain), do: [boolean: false]
  defp local(false, _chain), do: [boolean: true]

  defp local({op, meta, [l, r]}, _chain) when is_map_key(@booleans, op),
    do: [boolean: {Map.fetch!(@booleans, op), meta, [l, r]}]

  defp local({:not, _meta, [x]}, _chain), do: [boolean: x]

  defp local({:|>, _, [_, _]} = pipe, false) do
    [first | stages] = flatten(pipe)

    for i <- 0..(length(stages) - 1)//1,
        do: {:pipe_stage, rebuild(first, List.delete_at(stages, i))}
  end

  defp local({:ok, value}, _chain), do: [tag_swap: {:error, value}]
  defp local({:error, value}, _chain), do: [tag_swap: {:ok, value}]
  defp local({:{}, meta, [:ok | rest]}, _chain), do: [tag_swap: {:{}, meta, [:error | rest]}]
  defp local({:{}, meta, [:error | rest]}, _chain), do: [tag_swap: {:{}, meta, [:ok | rest]}]

  defp local(n, _chain) when is_integer(n), do: [literal: n + 1]
  defp local(s, _chain) when is_binary(s) and s != "", do: [literal: ""]

  defp local({kind, meta, [condition, arms]}, _chain)
       when kind in [:if, :unless] and is_list(arms) do
    case {Keyword.fetch(arms, :do), Keyword.fetch(arms, :else)} do
      {{:ok, yes}, {:ok, no}} -> [branch: {kind, meta, [condition, [do: no, else: yes]]}]
      {{:ok, _}, :error} -> [branch: {kind, meta, [{:!, meta, [condition]}, arms]}]
      _ -> []
    end
  end

  defp local(_node, _chain), do: []

  defp flatten({:|>, meta, [left, right]}), do: flatten(left) ++ [{meta, right}]
  defp flatten(first), do: [first]

  defp rebuild(first, stages),
    do: Enum.reduce(stages, first, fn {meta, stage}, acc -> {:|>, meta, [acc, stage]} end)
end
