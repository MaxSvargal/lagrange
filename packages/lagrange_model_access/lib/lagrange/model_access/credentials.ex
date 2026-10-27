defmodule Lagrange.ModelAccess.Credentials do
  @moduledoc """
  Where a launch reads the value of a credential variable (`testing/FR-049`):
  the module under `config :lagrange_model_access, Lagrange.ModelAccess.Credentials`,
  `Credentials.Env` when none is set. `Credentials.None` holds nothing.
  """
  @moduledoc tier: :internal

  @callback fetch(String.t()) :: {:ok, String.t()} | :error

  @doc false
  @spec provider() :: module()
  def provider, do: Lagrange.Config.get_env(:lagrange_model_access, __MODULE__, __MODULE__.Env)

  @doc false
  @spec fetch(String.t()) :: {:ok, String.t()} | :error
  def fetch(name) when is_binary(name), do: provider().fetch(name)

  @doc false
  @spec get(String.t()) :: String.t() | nil
  def get(name) when is_binary(name) do
    case fetch(name) do
      {:ok, value} -> value
      :error -> nil
    end
  end
end
