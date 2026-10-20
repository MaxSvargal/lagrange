defmodule Axonn.ModelAccess.Credentials do
  @moduledoc """
  Where a launch reads the value of a credential variable (`testing/FR-049`):
  the module under `config :axonn_model_access, Axonn.ModelAccess.Credentials`,
  `Credentials.Env` when none is set. `Credentials.None` holds nothing.
  """

  @callback fetch(String.t()) :: {:ok, String.t()} | :error

  @doc "The configured provider."
  @spec provider() :: module()
  def provider, do: Axonn.Config.get_env(:axonn_model_access, __MODULE__, __MODULE__.Env)

  @doc "`{:ok, value}` of the variable `name` from the configured provider, or `:error`."
  @spec fetch(String.t()) :: {:ok, String.t()} | :error
  def fetch(name) when is_binary(name), do: provider().fetch(name)

  @doc "The value of the variable `name` from the configured provider, or `nil`."
  @spec get(String.t()) :: String.t() | nil
  def get(name) when is_binary(name) do
    case fetch(name) do
      {:ok, value} -> value
      :error -> nil
    end
  end
end
