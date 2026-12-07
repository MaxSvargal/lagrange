defmodule PaymentProviders.TestConfig do
  @moduledoc """
  The application environment for one `async: false` test: each value set
  is put back as it was when the test exits.
  """

  @doc "Sets each `{key, value}` of `entries` under `app` until the test exits."
  @spec with_config(atom(), Enumerable.t()) :: :ok
  def with_config(app, entries) do
    Enum.each(entries, fn {key, value} ->
      restore(app, key)
      Application.put_env(app, key, value)
    end)
  end

  @doc "Unsets each of `keys` under `app` until the test exits."
  @spec without_config(atom(), [atom()]) :: :ok
  def without_config(app, keys) do
    Enum.each(keys, fn key ->
      restore(app, key)
      Application.delete_env(app, key)
    end)
  end

  @doc "The value of `key` under `app`."
  @spec get_env(atom(), atom(), term()) :: term()
  def get_env(app, key, default \\ nil), do: Application.get_env(app, key, default)

  defp restore(app, key) do
    previous = Application.fetch_env(app, key)

    ExUnit.Callbacks.on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(app, key, value)
        :error -> Application.delete_env(app, key)
      end
    end)
  end
end
