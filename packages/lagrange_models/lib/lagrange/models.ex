defmodule Lagrange.Models do
  @moduledoc """
  The one table of model figures (`model-access/FR-082`): per model id its
  family, CLI aliases, efforts, list prices in USD per million tokens for
  five token classes, an optional context step (`above:`) and fast prices.
  Each family names its weekly-limit window; `opus` is the reference family
  for token-class shares. A model release is an edit to `@rows` alone.
  """
  @moduledoc tier: :public

  use Boundary, top_level?: true

  @reference "opus"
  @windows %{
    "seven_day_opus" => "opus",
    "seven_day_sonnet" => "sonnet",
    "seven_day_haiku" => "haiku"
  }

  @rows %{
    # No `fast`: the Claude API does not offer fast output on this model yet.
    "claude-opus-5-6" => %{
      family: "opus",
      aliases: ["opus"],
      efforts: ~w(low medium high xhigh max),
      prices: %{input: 4, output: 20, cache_read: 0.20, cache_write_5m: 5, cache_write_1h: 8}
    },
    "claude-sonnet-5-6" => %{
      family: "sonnet",
      aliases: ["sonnet"],
      efforts: ~w(low medium high xhigh max),
      prices: %{input: 2, output: 10, cache_read: 0.10, cache_write_5m: 2.50, cache_write_1h: 4}
    },
    "claude-opus-5-5" => %{
      family: "opus",
      aliases: [],
      efforts: ~w(low medium high xhigh max),
      prices: %{input: 4, output: 20, cache_read: 0.20, cache_write_5m: 5, cache_write_1h: 8},
      fast: %{input: 8, output: 40}
    },
    "claude-sonnet-5-5" => %{
      family: "sonnet",
      aliases: [],
      efforts: ~w(low medium high xhigh max),
      prices: %{input: 2, output: 10, cache_read: 0.10, cache_write_5m: 2.50, cache_write_1h: 4}
    },
    "claude-sonnet-5" => %{
      family: "sonnet",
      aliases: [],
      efforts: ~w(low medium high),
      prices: %{input: 2, output: 10, cache_read: 0.10, cache_write_5m: 2.50, cache_write_1h: 4}
    },
    "claude-haiku-5-5" => %{
      family: "haiku",
      aliases: ["haiku"],
      efforts: ~w(low medium high),
      prices: %{
        input: 0.10,
        output: 0.50,
        cache_read: 0.01,
        cache_write_5m: 0.125,
        cache_write_1h: 0.20
      },
      above:
        {100_000,
         %{input: 0.50, output: 2.50, cache_read: 0.05, cache_write_5m: 0.625, cache_write_1h: 1}}
    },
    "claude-haiku-4-5-20251001" => %{
      family: "haiku",
      aliases: [],
      efforts: ~w(low medium high),
      prices: %{input: 1, output: 5, cache_read: 0.10, cache_write_5m: 1.25, cache_write_1h: 2}
    }
  }

  @aliases for {id, %{aliases: aliases}} <- @rows, alias <- aliases, into: %{}, do: {alias, id}

  @type row :: %{
          required(:family) => String.t(),
          required(:aliases) => [String.t()],
          required(:efforts) => [String.t()],
          required(:prices) => %{atom() => number()},
          optional(:above) => {pos_integer(), %{atom() => number()}},
          optional(:fast) => %{atom() => number()}
        }

  @doc "Every row, by model id."
  @spec rows() :: %{String.t() => row()}
  def rows, do: @rows

  @doc """
  The row of a full id, a provider id (`anthropic.<id>-v1:0`, `global.anthropic.<id>`,
  `<name>@<date>`) or a CLI alias, looked up in `rows`.
  """
  @spec row(String.t(), %{String.t() => row()}) :: row() | :unknown
  def row(key, rows \\ @rows) when is_binary(key) do
    id = Map.get(@aliases, key, key)

    Map.get(rows, id) ||
      Map.get(rows, provider_id(id), :unknown)
  end

  @spec family(String.t()) :: String.t() | :unknown
  def family(key) do
    case row(key) do
      %{family: family} -> family
      :unknown -> :unknown
    end
  end

  @doc "A row's prices at `context` tokens: its `above:` prices past the bound."
  @spec prices(row(), non_neg_integer()) :: %{atom() => number()}
  def prices(%{above: {bound, beyond}, prices: prices}, context) when context > bound,
    do: Map.merge(prices, beyond)

  def prices(%{prices: prices}, _context), do: prices

  @doc "The reference family's prices as shares of its input price."
  @spec shares() :: %{atom() => float()}
  def shares do
    %{prices: prices} = row(@reference)
    Map.new(prices, fn {class, price} -> {class, price / prices.input} end)
  end

  @doc "The family a rate-limit type names, such as `seven_day_opus`."
  @spec limit_family(String.t() | nil) :: String.t() | :unknown
  def limit_family(type), do: Map.get(@windows, type, :unknown)

  defp provider_id(id) do
    id
    |> String.replace_prefix("global.", "")
    |> String.replace_prefix("anthropic.", "")
    |> String.replace(~r/-v\d+:\d+$/, "")
    |> String.replace("@", "-")
  end
end
