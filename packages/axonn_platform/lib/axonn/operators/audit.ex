defmodule Axonn.Operators.Audit do
  @moduledoc """
  The read half of the operator audit. Writes are
  audited by `Axonn.Operators.Changes.Audit`; a tenant page an operator opens
  is recorded here, from the admin's `on_mount`.
  """

  alias Axonn.Operators.Operator

  @doc """
  Records that `operator` opened `page` for `tenant_id` (nil for a page no
  tenant owns). Once per hour: a reread within the hour writes nothing.
  """
  @spec record_read(Operator.t(), String.t(), Ash.UUID.t() | nil) :: :ok | {:error, term()}
  def record_read(%Operator{id: operator_id}, page, tenant_id) do
    hour = DateTime.utc_now() |> Map.merge(%{minute: 0, second: 0, microsecond: {0, 0}})

    Axonn.Operators.AuditEvent
    |> Ash.Changeset.for_create(
      :record_read,
      %{operator_id: operator_id, target_id: page, tenant_id: tenant_id, read_hour: hour},
      authorize?: false
    )
    |> Ash.create()
    |> case do
      {:ok, _event} -> :ok
      {:error, error} -> {:error, error}
    end
  end
end
