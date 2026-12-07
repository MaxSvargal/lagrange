defmodule LagrangePayments.Config do
  @moduledoc """
  The application environment as the package reads it (`testing/FR-025`).
  Compiled for the package's own `:test`, a value a test set with the test
  kit's `with_config/2` is read first; otherwise this is
  `Application.get_env/3`.
  """
  @moduledoc tier: :internal

  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config) do
    @doc "The value of `key` under `:lagrange_payments`, or `default`."
    @spec get_env(atom(), term()) :: term()
    def get_env(key, default \\ nil),
      do: LagrangeTestKit.Config.get_env(:lagrange_payments, key, default)
  else
    @doc "The value of `key` under `:lagrange_payments`, or `default`."
    @spec get_env(atom(), term()) :: term()
    def get_env(key, default \\ nil), do: Application.get_env(:lagrange_payments, key, default)
  end
end
