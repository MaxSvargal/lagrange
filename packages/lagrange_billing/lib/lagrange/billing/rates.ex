defmodule Lagrange.Billing.Rates do
  @moduledoc """
  The operator's exchange rates (`billing/FR-020`), from
  `config :lagrange_billing, Lagrange.Billing, rates: "USD:AMD=365,USD:EUR=0.92"`
  (the old `Lagrange.Billing.Rates, rates:` key is read when it is unset,
  `platform/FR-070`), and the one conversion every charge and purchase uses.
  """
  @moduledoc tier: :internal

  alias PaymentProviders.Money

  @whole_units ~w(AMD)

  @doc "The configured rates as `%{{from, to} => Decimal}`; a malformed pair is skipped."
  @spec all() :: %{{String.t(), String.t()} => Decimal.t()}
  def all, do: parse(configured(Lagrange.Billing) || configured(__MODULE__))

  @doc "Whether the old `Lagrange.Billing.Rates, rates:` key is set beside the new one."
  @spec both_keys_set?() :: boolean()
  def both_keys_set?, do: configured(Lagrange.Billing) != nil and configured(__MODULE__) != nil

  defp configured(key),
    do: :lagrange_billing |> Lagrange.Config.moved_env(key, []) |> Keyword.get(:rates)

  @doc false
  @spec parse(String.t() | nil) :: %{{String.t(), String.t()} => Decimal.t()}
  def parse(nil), do: %{}

  def parse(spec) when is_binary(spec) do
    for pair <- String.split(spec, ",", trim: true),
        [from, to, rate] <- [String.split(String.trim(pair), ~r/[:=]/)],
        {rate, ""} <- [Decimal.parse(rate)],
        Decimal.gt?(rate, 0),
        into: %{},
        do: {{Money.normalize(from), Money.normalize(to)}, rate}
  end

  @doc "The rate from `from` to `to`: 1 when they are the same, nil when none is set."
  @spec rate(String.t(), String.t(), map()) :: Decimal.t() | nil
  def rate(from, to, rates \\ all()) do
    from = Money.normalize(from)
    to = Money.normalize(to)
    if from == to, do: Decimal.new(1), else: Map.get(rates, {from, to})
  end

  @doc """
  `amount` minor units of `from` in minor units of `to`, rounded half-up to
  the smallest unit `to` is charged in (whole dram for AMD):
  `{:ok, amount, rate}`, or `:no_rate`.
  """
  @spec convert(integer(), String.t(), String.t(), map()) ::
          {:ok, integer(), Decimal.t()} | :no_rate
  def convert(amount, from, to, rates \\ all()) when is_integer(amount) do
    case rate(from, to, rates) do
      nil ->
        :no_rate

      rate ->
        step = step(to)

        units =
          amount
          |> Decimal.new()
          |> Decimal.div(unit(from))
          |> Decimal.mult(rate)
          |> Decimal.mult(unit(to))
          |> Decimal.div(step)
          |> Decimal.round(0, :half_up)

        {:ok, units |> Decimal.mult(step) |> Decimal.to_integer(), rate}
    end
  end

  defp step(currency) do
    if Money.normalize(currency) in @whole_units, do: unit(currency), else: Decimal.new(1)
  end

  defp unit(currency), do: Decimal.new(Integer.pow(10, Money.exponent(Money.normalize(currency))))
end
