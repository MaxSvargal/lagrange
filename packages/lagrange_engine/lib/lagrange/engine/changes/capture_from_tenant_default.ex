defmodule Lagrange.Engine.Changes.CaptureFromTenantDefault do
  @moduledoc """
  Sets a new run's raw-capture switch from its tenant's default.

  The run carries a copy because whether its stream was kept has to stay
  answerable from that run, years later, by the retention sweep. A tenant setting
  changed after the run must not rewrite its history. The same shape as
  `scope_snapshot`.

  ⚠️ `capture_raw_stream?` is outside `:admit`'s `accept` list: a caller who could
  set it could turn on verbatim retention for a tenant that never asked.

  A tenant that cannot be read leaves capture off, so a lookup failure can neither
  turn retention on nor fail admission.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Logger

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.force_change_attribute(
      changeset,
      :capture_raw_stream?,
      default_for(Ash.Changeset.get_attribute(changeset, :tenant_id))
    )
  end

  defp default_for(nil), do: false

  defp default_for(tenant_id) do
    case Lagrange.Engine.Tenants.fetch(tenant_id) do
      {:ok, %{capture_raw_stream_by_default?: default?}} ->
        default?

      other ->
        Logger.warning(
          "agents: could not read tenant #{inspect(tenant_id)} for its raw-capture " <>
            "default (#{inspect(other)}); admitting with capture off"
        )

        false
    end
  end
end
