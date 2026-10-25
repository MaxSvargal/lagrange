defmodule Axonn.ModelAccess.Credentials.Env do
  @moduledoc "Credentials read from the OS environment through `Axonn.Env` (`testing/FR-049`)."
  @moduledoc tier: :internal
  @behaviour Axonn.ModelAccess.Credentials

  @impl true
  def fetch(name) when is_binary(name) do
    case Axonn.Env.get(name) do
      nil -> :error
      value -> {:ok, value}
    end
  end
end
