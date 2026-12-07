defmodule LagrangePayments.Config do
  @moduledoc """
  The application environment as the package reads it (`testing/FR-025`).
  Values `with_env/2` set for the calling process are read first, so a
  provider takes one organization's credentials for one call
  (`platform/FR-362`). Compiled for the package's own `:test`, a value a test
  set with the test kit's `with_config/2` is read next; otherwise this is
  `Application.get_env/3`.
  """
  @moduledoc tier: :internal

  @key {__MODULE__, :env}

  @doc """
  Runs `fun` with `entries` read as the package's environment in the calling
  process, over the release's values, and restores what was set before.
  """
  @spec with_env(Enumerable.t(), (-> result)) :: result when result: term()
  def with_env(entries, fun) when is_function(fun, 0) do
    before = Process.get(@key)
    Process.put(@key, Map.merge(before || %{}, Map.new(entries)))

    try do
      fun.()
    after
      if before, do: Process.put(@key, before), else: Process.delete(@key)
    end
  end

  @doc "The value of `key` under `:lagrange_payments`, or `default`."
  @spec get_env(atom(), term()) :: term()
  def get_env(key, default \\ nil) do
    case Process.get(@key) do
      %{^key => value} -> value
      _unset -> release_env(key, default)
    end
  end

  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config) do
    defp release_env(key, default),
      do: LagrangeTestKit.Config.get_env(:lagrange_payments, key, default)
  else
    defp release_env(key, default), do: Application.get_env(:lagrange_payments, key, default)
  end
end
