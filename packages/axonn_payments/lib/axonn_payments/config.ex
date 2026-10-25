defmodule AxonnPayments.Config do
  @moduledoc """
  The application environment as the package reads it (`testing/FR-025`).
  Compiled for the package's own `:test`, a value a test set with the test
  kit's `with_config/2` is read first; otherwise this is
  `Application.get_env/3`.
  """
  @moduledoc tier: :internal

  if Mix.env() == :test and Code.ensure_loaded?(AxonnTestKit.Config) do
    @doc "The value of `key` under `:axonn_payments`, or `default`."
    @spec get_env(atom(), term()) :: term()
    def get_env(key, default \\ nil),
      do: AxonnTestKit.Config.get_env(:axonn_payments, key, default)
  else
    @doc "The value of `key` under `:axonn_payments`, or `default`."
    @spec get_env(atom(), term()) :: term()
    def get_env(key, default \\ nil), do: Application.get_env(:axonn_payments, key, default)
  end
end
