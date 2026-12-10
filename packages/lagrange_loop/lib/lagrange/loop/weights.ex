defmodule Lagrange.Loop.Weights do
  @moduledoc """
  A model call's weighted tokens (`coding-loop/FR-453`, `coding-loop/FR-2184`):
  its input, five-minute and one-hour cache-write, cache-read and output
  tokens, each times its weight in `loop: [budget: [weights:]]`, summed and
  rounded to an integer. The defaults are `Lagrange.Models.shares/0`.
  """
  @moduledoc tier: :internal

  @classes [:input, :cache_creation, :cache_creation_1h, :cache_read, :output]
  @shares Lagrange.Models.shares()
  @defaults [
    input: @shares.input,
    cache_creation: @shares.cache_write_5m,
    cache_creation_1h: @shares.cache_write_1h,
    cache_read: @shares.cache_read,
    output: @shares.output
  ]

  @type t :: [
          input: number(),
          cache_creation: number(),
          cache_creation_1h: number(),
          cache_read: number(),
          output: number()
        ]

  @doc "The default weights, the reference family's price shares of the five token classes."
  @spec defaults() :: t()
  def defaults, do: @defaults

  @doc "Weight 1 for every class: `weigh/2` with these is the raw sum (`coding-loop/FR-1649`)."
  @spec raw() :: t()
  def raw, do: Enum.map(@classes, &{&1, 1.0})

  @doc "The weights `config` sets, the defaults for each class it leaves out."
  @spec from(keyword()) :: t()
  def from(config) do
    set = config |> Keyword.get(:budget, []) |> Keyword.get(:weights, [])
    Keyword.merge(@defaults, set)
  end

  @doc "Checks a `weights:` setting: only the five classes, each a non-negative number."
  @spec validate!(term()) :: keyword()
  def validate!(weights) do
    weights = Keyword.validate!(weights, @classes)

    for {class, w} <- weights,
        not (is_number(w) and w >= 0),
        do: raise(ArgumentError, "loop budget weights #{class}: must be a number, 0 or more")

    weights
  end

  @doc """
  The weighted tokens of `counts`, a map with some of `:input`,
  `:cache_creation` (every cache write), `:cache_write_1h` (the one-hour
  writes among them), `:cache_read` and `:output` (a missing class is 0), or
  of a `turn` event's data with the string keys. Writes not split by TTL
  weigh as five-minute writes.
  """
  @spec weigh(map(), t()) :: non_neg_integer()
  def weigh(counts, weights \\ @defaults) do
    hour = count(counts, :cache_write_1h)

    %{
      input: count(counts, :input),
      cache_creation: max(count(counts, :cache_creation) - hour, 0),
      cache_creation_1h: hour,
      cache_read: count(counts, :cache_read),
      output: count(counts, :output)
    }
    |> Enum.map(fn {class, n} -> n * Keyword.get(weights, class, @defaults[class]) end)
    |> Enum.sum()
    |> round()
  end

  defp count(counts, key), do: counts[key] || counts[Atom.to_string(key)] || 0
end
