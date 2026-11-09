defmodule Gatehouse.PackageSurface.Api.Evaluate do
  @moduledoc """
  The list a module's `events/0` returns, read from its source without
  running it, for the telemetry rows of `Gatehouse.PackageSurface.Api`.
  """
  @moduledoc tier: :internal

  @doc """
  Reads the list `events/0` returns without running it: atoms, lists, `++`,
  `@attribute`, `var = ...`, `for` and `Enum.map`/`flat_map` over lists.
  Anything else drops the body.
  """
  def evaluate(ast, attributes) do
    case value(ast, %{attributes: attributes}) do
      {:ok, events} when is_list(events) ->
        if Enum.all?(events, &(is_list(&1) and Enum.all?(&1, fn part -> is_atom(part) end))),
          do: events,
          else: []

      _other ->
        []
    end
  end

  defp value(atom, _binding) when is_atom(atom), do: {:ok, atom}
  defp value([], _binding), do: {:ok, []}

  defp value([{:|, _, [head, tail]}], binding) do
    with {:ok, head} <- value(head, binding),
         {:ok, tail} when is_list(tail) <- value(tail, binding),
         do: {:ok, [head | tail]}
  end

  defp value([head | tail], binding) do
    with {:ok, head} <- value(head, binding),
         {:ok, tail} <- value(tail, binding),
         do: {:ok, [head | tail]}
  end

  defp value({:++, _, [left, right]}, binding) do
    with {:ok, left} when is_list(left) <- value(left, binding),
         {:ok, right} when is_list(right) <- value(right, binding),
         do: {:ok, left ++ right}
  end

  defp value({:@, _, [{name, _, context}]}, binding) when is_atom(context) do
    case Map.fetch(binding.attributes, name) do
      {:ok, ast} -> value(ast, binding)
      :error -> :error
    end
  end

  defp value({:__block__, _, [_ | _] = exprs}, binding), do: block(exprs, binding)

  defp value({:for, _, args}, binding) when is_list(args) do
    case Enum.split(args, -1) do
      {generators, [[do: body]]} -> comprehend(generators, body, binding)
      _other -> :error
    end
  end

  defp value({{:., _, [{:__aliases__, _, [:Enum]}, map]}, _, [source, fun]}, binding)
       when map in [:map, :flat_map] do
    with {:ok, items} when is_list(items) <- value(source, binding) do
      Enum.reduce_while(items, {:ok, []}, fn item, {:ok, acc} ->
        case apply_fun(fun, item, binding) do
          {:ok, result} when map == :map -> {:cont, {:ok, acc ++ [result]}}
          {:ok, result} when is_list(result) -> {:cont, {:ok, acc ++ result}}
          _error -> {:halt, :error}
        end
      end)
    else
      _other -> :error
    end
  end

  defp value({:&, _, [1]}, binding), do: Map.fetch(binding, {:capture, 1})

  defp value({name, _, context}, binding) when is_atom(name) and is_atom(context) do
    with {:ok, bound} <- Map.fetch(binding, {:var, name}), do: {:ok, bound}
  end

  defp value(_other, _binding), do: :error

  defp block([last], binding), do: value(last, binding)

  defp block([{:=, _, [{name, _, context}, expr]} | rest], binding)
       when is_atom(name) and is_atom(context) do
    with {:ok, bound} <- value(expr, binding),
         do: block(rest, Map.put(binding, {:var, name}, bound))
  end

  defp block(_exprs, _binding), do: :error

  defp apply_fun({:&, _, [body]}, item, binding),
    do: value(body, Map.put(binding, {:capture, 1}, item))

  defp apply_fun({:fn, _, [{:->, _, [[{name, _, context}], body]}]}, item, binding)
       when is_atom(name) and is_atom(context),
       do: value(body, Map.put(binding, {:var, name}, item))

  defp apply_fun(_fun, _item, _binding), do: :error

  defp comprehend([], body, binding) do
    with {:ok, item} <- value(body, binding), do: {:ok, [item]}
  end

  defp comprehend([{:<-, _, [{name, _, context}, source]} | rest], body, binding)
       when is_atom(name) and is_atom(context) do
    with {:ok, items} when is_list(items) <- value(source, binding) do
      Enum.reduce_while(items, {:ok, []}, fn item, {:ok, acc} ->
        case comprehend(rest, body, Map.put(binding, {:var, name}, item)) do
          {:ok, more} -> {:cont, {:ok, acc ++ more}}
          _error -> {:halt, :error}
        end
      end)
    else
      _other -> :error
    end
  end

  defp comprehend(_generators, _body, _binding), do: :error
end
