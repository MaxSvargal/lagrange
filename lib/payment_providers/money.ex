defmodule PaymentProviders.Money do
  @moduledoc """
  Amounts are integers in a currency's minor unit everywhere in the package
  and the application. A provider that takes a decimal
  string converts at its edge, by the currency's ISO 4217 exponent. A
  string that does not convert exactly is `:error`, so it never matches an
  order.
  """
  @moduledoc tier: :public

  @exponents %{
    "BHD" => 3,
    "BIF" => 0,
    "CLP" => 0,
    "DJF" => 0,
    "GNF" => 0,
    "IQD" => 3,
    "ISK" => 0,
    "JOD" => 3,
    "JPY" => 0,
    "KMF" => 0,
    "KRW" => 0,
    "KWD" => 3,
    "LYD" => 3,
    "OMR" => 3,
    "PYG" => 0,
    "RWF" => 0,
    "TND" => 3,
    "UGX" => 0,
    "VND" => 0,
    "VUV" => 0,
    "XAF" => 0,
    "XOF" => 0,
    "XPF" => 0
  }

  @doc "The number of decimal places of `currency`'s major unit."
  @spec exponent(String.t()) :: non_neg_integer()
  def exponent(currency), do: Map.get(@exponents, normalize(currency), 2)

  @doc "The currency code in upper case, as ISO 4217 writes it."
  @spec normalize(String.t() | atom()) :: String.t()
  def normalize(currency), do: currency |> to_string() |> String.upcase()

  @doc ~S'`amount` minor units as a decimal string: `to_decimal_string(1050, "RUB") == "10.50"`.'
  @spec to_decimal_string(integer(), String.t()) :: String.t()
  def to_decimal_string(amount, currency) when is_integer(amount) do
    sign = if amount < 0, do: "-", else: ""
    digits = amount |> abs() |> Integer.to_string()

    case exponent(currency) do
      0 ->
        sign <> digits

      places ->
        padded = String.pad_leading(digits, places + 1, "0")
        {major, minor} = String.split_at(padded, -places)
        sign <> major <> "." <> minor
    end
  end

  @doc """
  The minor units a decimal string names in `currency`, or `:error` when it
  is not a number or has more decimal places than the currency.
  """
  @spec from_decimal_string(term(), String.t()) :: {:ok, integer()} | :error
  def from_decimal_string(value, currency) when is_binary(value) do
    places = exponent(currency)

    case Regex.run(~r/^(-?)(\d+)(?:\.(\d+))?$/, String.trim(value)) do
      [_all, sign, major] ->
        {:ok, signed(sign, String.to_integer(major) * pow10(places))}

      [_all, sign, major, minor] ->
        trimmed = String.trim_trailing(minor, "0")

        if String.length(trimmed) <= places do
          minor_units =
            String.to_integer(String.pad_trailing(trimmed, places, "0") <> "0") |> div(10)

          {:ok, signed(sign, String.to_integer(major) * pow10(places) + minor_units)}
        else
          :error
        end

      nil ->
        :error
    end
  end

  def from_decimal_string(_value, _currency), do: :error

  defp signed("-", amount), do: -amount
  defp signed(_sign, amount), do: amount

  defp pow10(places), do: Integer.pow(10, places)
end
