defmodule Lagrange.ModelAccess.Config do
  @moduledoc """
  ModelAccess's configuration (`model-access/FR-043`): a module's settings are
  `config :lagrange_model_access, <module>`; `config :lagrange_model_access,
  Lagrange.ModelAccess` holds `pubsub:` and `task_supervisor:`, which default to
  the platform's. `config :lagrange_model_access, :residency` maps each data
  class to the jurisdictions it may be processed in (`model-access/FR-064`).
  """

  @app :lagrange_model_access

  @doc "Every key under `config :lagrange_model_access, Lagrange.ModelAccess`."
  @spec all() :: keyword()
  def all, do: Lagrange.Config.get_env(@app, Lagrange.ModelAccess, [])

  @doc "The settings of `module`, `config :lagrange_model_access, module`."
  @spec of(module()) :: keyword()
  def of(module), do: Lagrange.Config.get_env(@app, module, [])

  @doc false
  @spec residency() :: %{atom() => [atom()]} | nil
  def residency do
    case Lagrange.Config.get_env(@app, :residency, nil) do
      nil -> nil
      classes -> Map.new(classes)
    end
  end

  # The per-million-token input and output prices in USD the deployment sets
  # for a model the catalog does not price (`model-access/FR-070`), read from
  # `OPENAI_COMPATIBLE_USD_PER_MTOK` as two numbers, `"0.5,1.5"`. `nil` when it
  # is unset or does not hold two non-negative numbers.
  @doc false
  @spec unpriced_usd_per_mtok() :: %{input: Decimal.t(), output: Decimal.t()} | nil
  def unpriced_usd_per_mtok do
    case unpriced_price() do
      {:ok, rates} -> rates
      _unset_or_malformed -> nil
    end
  end

  @doc false
  @spec unpriced_price() ::
          :unset | {:ok, %{input: Decimal.t(), output: Decimal.t()}} | {:malformed, String.t()}
  def unpriced_price do
    case Lagrange.Env.get("OPENAI_COMPATIBLE_USD_PER_MTOK") do
      value when value in [nil, ""] -> :unset
      value -> parse_price(value)
    end
  end

  defp parse_price(value) do
    with [input, output] <- value |> String.split(",") |> Enum.map(&price/1),
         true <- Enum.all?([input, output], &match?(%Decimal{}, &1)) do
      {:ok, %{input: input, output: output}}
    else
      _malformed -> {:malformed, value}
    end
  end

  defp price(text) do
    case Decimal.parse(String.trim(text)) do
      {%Decimal{sign: 1, coef: coef} = decimal, ""} when is_integer(coef) -> decimal
      _malformed_or_negative -> nil
    end
  end

  @doc "The PubSub ModelAccess broadcasts on."
  @spec pubsub() :: atom()
  def pubsub, do: Keyword.get_lazy(all(), :pubsub, &Lagrange.Platform.Config.pubsub/0)

  @doc "The task supervisor ModelAccess starts its unlinked work under."
  @spec task_supervisor() :: atom()
  def task_supervisor,
    do: Keyword.get_lazy(all(), :task_supervisor, &Lagrange.Platform.Config.task_supervisor/0)
end
