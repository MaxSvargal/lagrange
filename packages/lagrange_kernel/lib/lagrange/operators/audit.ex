defmodule Lagrange.Operators.Audit do
  @moduledoc """
  The read half of the operator audit. Writes are
  audited by `Lagrange.Operators.Changes.Audit`; a tenant page an operator opens
  is recorded here, from the admin's `on_mount`.
  """

  alias Lagrange.Operators.Operator

  @unnamed ~w(read template_saved sign_in sign_in_failed locked step_up_failed
              passkey_counter_regressed add_passkey remove_passkey studio_handoff
              request_plan_change request_cancel request_credit)

  @doc """
  Records that `operator` opened `page` for `tenant_id` (nil for a page no
  tenant owns). Once per hour: a reread within the hour writes nothing.
  """
  @spec record_read(Operator.t(), String.t(), Ash.UUID.t() | nil) :: :ok | {:error, term()}
  def record_read(%Operator{id: operator_id}, page, tenant_id) do
    hour = DateTime.utc_now() |> Map.merge(%{minute: 0, second: 0, microsecond: {0, 0}})

    Lagrange.Operators.AuditEvent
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

  @doc """
  Every action an entry can name, sorted: the writes of each resource that
  adopts `Lagrange.Resource.OperatorAccess` and of an operator, and the acts
  recorded by name: sign-ins, passkeys, reads, saves and billing requests.
  """
  @spec actions() :: [String.t()]
  def actions do
    actions =
      for {app, _description, _version} <- Application.loaded_applications(),
          domain <- Application.get_env(app, :ash_domains, []),
          resource <- Ash.Domain.Info.resources(domain),
          resource == Operator or Lagrange.Resource.OperatorAccess in Spark.extensions(resource),
          %{type: type, name: name} <- Ash.Resource.Info.actions(resource),
          type != :read,
          into: MapSet.new(@unnamed),
          do: to_string(name)

    Enum.sort(actions)
  end
end
