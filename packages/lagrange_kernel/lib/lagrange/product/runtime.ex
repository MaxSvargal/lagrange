defmodule Lagrange.Product.Runtime do
  @moduledoc """
  The platform's settings as a product's `runtime.exs` reads them (`platform/FR-087`).

      for {app, opts} <- Lagrange.Product.Runtime.config(MyProduct.Product, config_env()),
          do: config(app, opts)

  The rows are `Lagrange.Product.Names`'. An empty or whitespace-only variable counts as
  unset, since a host's environment file writes a variable it has no value for as empty. A row's `former` names are
  read when its variable is unset. A row whose variable is
  unset is left out, so what `config/*.exs` or a package's default says still holds. Two rows
  that set one option merge their keyword lists; otherwise the later row wins.
  """
  @moduledoc tier: :extension

  alias Lagrange.Product.Names

  @doc """
  What to `config` for `product` in `env`, as `{app, options}`. Raises naming each variable
  a row requires in `env` and the environment does not hold.
  """
  @spec config(module(), atom()) :: [{atom(), keyword()}]
  def config(product, env) do
    product |> Names.app() |> load()
    rows = Enum.filter(Names.rows(product), &(&1.variable && env not in &1.not_in))
    values = for row <- rows, value <- [read(row)], value != nil, do: {row.setting, value}

    missing!(rows, values, env)

    values
    |> Enum.group_by(fn {{app, _key, _option}, _value} -> app end)
    |> Enum.map(fn {app, held} -> {app, nest(held)} end)
  end

  defp read(%{variable: variable, parse: parse} = row) do
    value = Enum.find_value([variable | Map.get(row, :former, [])], &present/1)

    if value && is_function(parse, 1), do: parse.(value), else: value
  end

  defp present(variable) do
    value = Lagrange.Env.get(variable)
    if value && String.trim(value) != "", do: value
  end

  defp missing!(rows, values, env) do
    set = Enum.map(values, &elem(&1, 0))

    missing =
      rows
      |> Enum.filter(&(env in &1.required_in))
      |> Enum.group_by(& &1.variable)
      |> Enum.reject(fn {_variable, required} -> Enum.any?(required, &(&1.setting in set)) end)
      |> Enum.map(&elem(&1, 0))

    case missing do
      [] ->
        :ok

      missing ->
        raise ArgumentError,
              "environment variable #{Enum.join(Enum.sort(missing), ", ")} is missing; " <>
                "#{inspect(env)} requires it."
    end
  end

  defp nest(held) do
    held
    |> Enum.group_by(fn {{_app, key, _option}, _value} -> key end)
    |> Enum.flat_map(fn
      {nil, options} -> merge(options)
      {key, options} -> [{key, merge(options)}]
    end)
  end

  defp merge(options) do
    Enum.reduce(options, [], fn {{_app, _key, option}, value}, merged ->
      Keyword.update(merged, option, value, fn
        held when is_list(held) and is_list(value) -> Keyword.merge(held, value)
        _held -> value
      end)
    end)
  end

  defp load(app, seen \\ MapSet.new()) do
    _loaded_or_not = Application.load(app)

    app
    |> Application.spec(:applications)
    |> List.wrap()
    |> Enum.reduce(MapSet.put(seen, app), fn dependency, seen ->
      if dependency in seen, do: seen, else: load(dependency, seen)
    end)
  end
end
