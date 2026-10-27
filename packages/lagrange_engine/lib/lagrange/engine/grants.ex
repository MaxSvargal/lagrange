defmodule Lagrange.Engine.Grants do
  @moduledoc "A role's grant of platform tools, through the harness port (`agents/FR-429`, `engine/FR-441`)."
  @moduledoc tier: :internal

  alias Lagrange.Engine.Harness

  @spec ceilings(:run | :variant | :capture) :: map()
  def ceilings(kind), do: Harness.grant_ceilings(kind)

  defdelegate held(), to: Harness, as: :grants_held
  defdelegate grant(scope), to: Harness
  defdelegate allow(token, names, profiles), to: Harness
  defdelegate allows?(grant, tool), to: Harness
  defdelegate revoke(token), to: Harness
  defdelegate revoke_run(run_id), to: Harness
  defdelegate lookup(token), to: Harness
  defdelegate spend(token, tool), to: Harness
end
