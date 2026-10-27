defmodule Lagrange.Billing.Secret do
  @moduledoc """
  A provider credential that never prints: `inspect/2` shows
  `#Lagrange.Billing.Secret<redacted>`, so it stays hidden in config, crash
  reports and error messages. Only `reveal/1` returns the value, and only the
  provider module calls it.
  """
  @enforce_keys [:value]
  defstruct [:value]

  @type t :: %__MODULE__{value: String.t()}

  @spec new(String.t()) :: t()
  def new(value) when is_binary(value), do: %__MODULE__{value: value}

  @spec reveal(t()) :: String.t()
  def reveal(%__MODULE__{value: value}), do: value

  defimpl Inspect do
    def inspect(_secret, _opts), do: "#Lagrange.Billing.Secret<redacted>"
  end
end
