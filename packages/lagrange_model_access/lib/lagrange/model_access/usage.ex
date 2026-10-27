defmodule Lagrange.ModelAccess.Usage do
  @moduledoc """
  What one model invocation consumed, and how well the platform knows it.

  Usage is defined here, not by any adapter: the CLI only observes it
  (`Lagrange.ModelAccess.Cli.Events.extract_usage/1`), and metering depends on
  this shape with or without an adapter configured.

  `:unmeterable` is not a measured zero. A run that consumed nothing and a run
  whose usage could not be read must stay distinct, since only the second is
  a gap worth chasing; the ledger records it as `quantity: nil` with
  `measurement: :unmeterable`.

  `:self_reported` is not `:platform_observed`. `total_cost_usd` is the
  harness's own estimate, so the delegated path is always `:self_reported`.
  """
  @moduledoc tier: :internal

  alias Lagrange.ModelAccess.Usage

  @token_fields [
    :input_tokens,
    :output_tokens,
    :cache_creation_input_tokens,
    :cache_read_input_tokens
  ]

  @measurements [:platform_observed, :self_reported]

  @typedoc """
  How well the platform knows the figure.

  `:unmeterable` is not a member: it is the absence of a reading, not a
  quality of one.
  """
  @type measurement :: :platform_observed | :self_reported

  @typedoc """
  A usage reading, or the term that says there was none.

  The unwrapped form a metering handler branches on; observations return
  `t:extraction/0`.
  """
  @type reading :: t() | :unmeterable

  @typedoc "What an observation returns: a reading it built, or that it read none."
  @type extraction :: {:ok, t()} | :unmeterable

  @typedoc "One invocation's consumption, as far as it is known."
  @type t :: %{
          required(:measurement) => measurement(),
          required(:input_tokens) => non_neg_integer(),
          required(:output_tokens) => non_neg_integer(),
          required(:cache_creation_input_tokens) => non_neg_integer(),
          required(:cache_read_input_tokens) => non_neg_integer(),
          required(:total_cost_usd) => number() | nil
        }

  @doc """
  The four token counts a usage reading carries.

  Atoms are the platform's spelling. Adapters translate from the provider's
  (the harness mixes `snake_case` and `camelCase`, and a wrong casing reads as
  `nil`).
  """
  @spec token_fields() :: [atom(), ...]
  def token_fields, do: @token_fields

  @doc "Every measurement quality a usage reading may claim."
  @spec measurements() :: [measurement(), ...]
  def measurements, do: @measurements

  @doc """
  The term recorded when no usable usage was present: an unread figure is not
  a zero.
  """
  @spec unmeterable() :: :unmeterable
  def unmeterable, do: :unmeterable

  @doc """
  Whether a provider's raw usage map carries anything worth recording.

  True when at least one of `field_names` (the provider's spelling) holds an
  integer. A map with only `service_tier`, or counts as strings, would
  otherwise be recorded as a measured zero.
  """
  @spec present?(map(), [String.t() | atom(), ...]) :: boolean()
  def present?(raw, field_names) when is_map(raw) and is_list(field_names) do
    Enum.any?(field_names, fn field -> is_integer(Map.get(raw, field)) end)
  end

  def present?(_raw, _field_names), do: false

  @doc """
  Builds a reading, defaulting absent token counts to zero.

  Only safe once `present?/2` has said there is a reading at all.
  """
  @spec new(measurement(), %{optional(atom()) => non_neg_integer()}, number() | nil) :: t()
  def new(measurement, counts, total_cost_usd) when measurement in @measurements do
    @token_fields
    |> Map.new(fn field -> {field, Map.get(counts, field, 0)} end)
    |> Map.put(:measurement, measurement)
    |> Map.put(:total_cost_usd, total_cost_usd)
  end

  @doc """
  Whether `term` is a usage reading rather than the absence of one.
  """
  @spec reading?(Usage.reading()) :: boolean()
  def reading?(:unmeterable), do: false
  def reading?(usage) when is_map(usage), do: true
end
