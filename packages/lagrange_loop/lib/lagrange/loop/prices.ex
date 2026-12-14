defmodule Lagrange.Loop.Prices do
  @moduledoc """
  What a model call costs in USD (`coding-loop/FR-2166`): its tokens times the
  price per million tokens of its model, chosen by the longest key of the
  table that is a substring of the call's model id. The defaults are the
  `Lagrange.Models` rows' list prices (source date 2026-11-03, the published
  price list); `loop: [budget: [prices:]]` replaces or adds keys.

  A key's entry is `[input:, output:, cache_read:, cache_write_5m:,
  cache_write_1h:]` in USD per million tokens, with an optional `above: N`
  and `beyond: [...]` (the same five names) that applies to every token of a
  call whose context exceeds `N`.
  """
  @moduledoc tier: :internal

  @names [:input, :output, :cache_read, :cache_write_5m, :cache_write_1h]

  @typedoc "A price table: model key to its prices and optional context step."
  @type t :: %{String.t() => %{prices: map(), above: {pos_integer(), map()} | nil}}

  @doc "The platform defaults, one key per model family, read from `Lagrange.Models`."
  @spec defaults() :: t()
  def defaults do
    for {_id, %{family: family, aliases: aliases} = row} <- Lagrange.Models.rows(),
        family in aliases,
        into: %{} do
      {family, %{prices: Map.take(row.prices, @names), above: Map.get(row, :above)}}
    end
  end

  @doc "The table `config` sets over the defaults."
  @spec from(keyword()) :: t()
  def from(config) do
    set = config |> Keyword.get(:budget, []) |> Keyword.get(:prices, [])
    Map.merge(defaults(), normalize(set))
  end

  @doc "Checks a `prices:` setting; raises `ArgumentError` on a bad entry, returns it otherwise."
  @spec validate!(term()) :: keyword()
  def validate!(prices) when is_list(prices) do
    for {key, entry} <- prices do
      unless Keyword.keyword?(entry),
        do: raise(ArgumentError, "loop budget prices #{key}: must be a keyword list")

      entry = Keyword.validate!(entry, @names ++ [:above, :beyond])
      check_set!(key, Keyword.take(entry, @names))

      case {entry[:above], entry[:beyond]} do
        {nil, nil} ->
          :ok

        {n, beyond} when is_integer(n) and n > 0 and is_list(beyond) ->
          check_set!(key, beyond)

        _ ->
          raise ArgumentError,
                "loop budget prices #{key}: above: must be a positive integer, with beyond: the prices past it"
      end
    end

    prices
  end

  def validate!(_other),
    do: raise(ArgumentError, "loop budget prices: must be a keyword list of model keys")

  defp check_set!(key, set) do
    set = Keyword.validate!(set, @names)

    for name <- @names do
      case Keyword.fetch(set, name) do
        {:ok, p} when is_number(p) and p >= 0 ->
          :ok

        {:ok, _} ->
          raise ArgumentError, "loop budget prices #{key} #{name}: must be a number, 0 or more"

        :error ->
          raise ArgumentError, "loop budget prices #{key}: price #{name} is missing"
      end
    end
  end

  defp normalize(set) do
    for {key, entry} <- validate!(set), into: %{} do
      above =
        case entry[:above] do
          nil -> nil
          n -> {n, Map.new(entry[:beyond])}
        end

      {to_string(key), %{prices: entry |> Keyword.take(@names) |> Map.new(), above: above}}
    end
  end

  @doc """
  The price set of `model` at `context` tokens, or `nil` when no key of
  `table` is a substring of the model id.
  """
  @spec price(t(), String.t() | nil, non_neg_integer()) :: map() | nil
  def price(_table, nil, _context), do: nil

  def price(table, model, context) do
    table
    |> Enum.filter(fn {key, _} -> String.contains?(model, key) end)
    |> Enum.max_by(fn {key, _} -> String.length(key) end, fn -> nil end)
    |> case do
      nil -> nil
      {_key, %{above: {n, beyond}, prices: prices}} when context > n -> Map.merge(prices, beyond)
      {_key, %{prices: prices}} -> prices
    end
  end

  @doc """
  The USD cost of one call (`:input`, `:output`, `:cache_read`,
  `:cache_write_5m`, `:cache_write_1h`, `:context` as `Stream.calls/1` gives
  them) at `prices`, as one of `price/3`'s sets.
  """
  @spec cost(map(), map()) :: float()
  def cost(prices, call) do
    (call.input * prices.input + call.output * prices.output +
       call.cache_read * prices.cache_read + call.cache_write_5m * prices.cache_write_5m +
       call.cache_write_1h * prices.cache_write_1h) / 1_000_000
  end
end
