defmodule Lagrange.ModelAccess.Credentials.Env do
  @moduledoc "Credentials read from the OS environment through `Lagrange.Env` (`testing/FR-049`)."
  @moduledoc tier: :internal
  @behaviour Lagrange.ModelAccess.Credentials

  @impl true
  def fetch(name) when is_binary(name) do
    case Lagrange.Env.get(name) do
      nil -> :error
      value -> {:ok, value}
    end
  end
end
