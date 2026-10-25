defmodule Axonn.ModelAccess.Credentials.None do
  @moduledoc "No credentials: every name is `:error` (`testing/FR-049`)."
  @moduledoc tier: :internal
  @behaviour Axonn.ModelAccess.Credentials

  @impl true
  def fetch(name) when is_binary(name), do: :error
end
