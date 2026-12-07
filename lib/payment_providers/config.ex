defmodule PaymentProviders.Config do
  @moduledoc """
  The package's configuration: a value the caller passed as an option, else
  `Application.get_env(:payment_providers, key)`.
  """
  @moduledoc tier: :internal

  @doc "The value of `key` under `:payment_providers`, or `default`."
  @spec get_env(atom(), term()) :: term()
  def get_env(key, default \\ nil), do: Application.get_env(:payment_providers, key, default)

  @doc "The value of `key` in `opts`, else under `:payment_providers`, else `default`."
  @spec get(keyword(), atom(), term()) :: term()
  def get(opts, key, default \\ nil) do
    case Keyword.fetch(opts, key) do
      {:ok, value} -> value
      :error -> get_env(key, default)
    end
  end
end
