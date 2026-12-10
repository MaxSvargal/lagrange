defmodule Lagrange.Loop.Stand.Failure do
  @moduledoc "A broken check of the stand's world (`coding-loop/FR-2188`)."
  @moduledoc tier: :internal
  defexception [:message]
end
