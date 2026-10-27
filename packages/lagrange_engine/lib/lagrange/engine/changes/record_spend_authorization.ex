defmodule Lagrange.Engine.Changes.RecordSpendAuthorization do
  @moduledoc """
  Writes the spend authorization of a budget lift in the
  transaction that raises the budget (`metering/FR-037`), so no lift is
  without its record.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, context) do
    Ash.Changeset.after_action(changeset, fn changeset, run ->
      record(changeset, run, context)
    end)
  end

  defp record(changeset, run, context) do
    attrs = %{
      tenant_ref: run.tenant_id,
      run_ref: run.id,
      lifted_by: Ash.Changeset.get_argument(changeset, :lifted_by),
      actor_ref: Ash.Changeset.get_argument(changeset, :actor_ref) || actor_ref(context),
      amount_usd: Ash.Changeset.get_argument(changeset, :amount_usd),
      reason: Ash.Changeset.get_argument(changeset, :reason)
    }

    case Lagrange.Engine.Meter.record_spend_authorization(attrs) do
      {:ok, _authorization} -> {:ok, run}
      {:error, reason} -> {:error, reason}
    end
  end

  defp actor_ref(%{actor: %{id: id}}) when is_binary(id), do: id
  defp actor_ref(_context), do: nil
end
