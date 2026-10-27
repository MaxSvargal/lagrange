defmodule Lagrange.Engine.Changes.StampTenantFromRun do
  @moduledoc """
  Fills a gate's `tenant_id` from the run it belongs to.

  `Lagrange.Engine.Gate` owns a `tenant_id` column,
  and a gate's tenant is never a
  fact of its own: it is the tenant of the run being suspended. A caller that
  could supply it could open a gate in a tenant that does not own the run, so
  `:open` does not accept the attribute and this change writes it instead.

  ⚠️ It only fills an ABSENT value: overwriting Ash's stamp from the changeset's tenant
  would turn a cross-tenant reach into a silent success instead of a policy refusal.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, &stamp/1)
  end

  defp stamp(changeset) do
    case Ash.Changeset.get_attribute(changeset, :tenant_id) do
      nil -> from_run(changeset)
      _already_known -> changeset
    end
  end

  defp from_run(changeset) do
    run_id = Ash.Changeset.get_attribute(changeset, :run_id)

    case Ash.get(Lagrange.Engine.Run, run_id, authorize?: false) do
      {:ok, run} ->
        Ash.Changeset.force_change_attribute(changeset, :tenant_id, run.tenant_id)

      {:error, error} ->
        Ash.Changeset.add_error(changeset, error)
    end
  end
end
