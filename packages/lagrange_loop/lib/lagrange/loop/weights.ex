defmodule Lagrange.Loop.Weights do
  @moduledoc """
  A model call's weighted tokens (`coding-loop/FR-453`): its input,
  cache-creation, cache-read and output tokens, each times its weight in
  `loop: [budget: [weights:]]`, summed and rounded to an integer. The
  defaults are the price shares of the token classes.
  """
  @moduledoc tier: :internal

  @classes [:input, :cache_creation, :cache_read, :output]
  @defaults [input: 1.0, cache_creation: 1.25, cache_read: 0.1, output: 5.0]

  @type t :: [input: number(), cache_creation: number(), cache_read: number(), output: number()]

  @doc "The default weights, the price shares of the four token classes."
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

  @doc "Checks a `weights:` setting: only the four classes, each a non-negative number."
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
  `:cache_creation`, `:cache_read` and `:output` (a missing class is 0), or
  of a `turn` event's data with the string keys.
  """
  @spec weigh(map(), t()) :: non_neg_integer()
  def weigh(counts, weights \\ @defaults) do
    @classes
    |> Enum.map(fn class ->
      (counts[class] || counts[Atom.to_string(class)] || 0) * Keyword.fetch!(weights, class)
    end)
    |> Enum.sum()
    |> round()
  end
end
