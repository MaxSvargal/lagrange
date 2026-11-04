defmodule Lagrange.Operators.Changes.Audit do
  @moduledoc """
  Audits an operator's write on a resource that adopts
  `Lagrange.Resource.OperatorAccess`. `PrependBypass` adds it as a global change
  on every create, update and destroy action.

  It does nothing for any actor but an `%Lagrange.Operators.Operator{}`, and
  nothing on an `ash_events` log, whose row is written from inside an act that
  is already audited. For an operator:

  * the write needs a non-blank reason: the action's `reason` argument, else
    `context.operator_reason` (or the same key under `shared`). Without one the
    write is refused. Work in the operator's own house tenant is recorded with
    the reason `"house tenant work"`, decided by the record's tenant so it
    cannot reach a customer's record;
  * a map under `context.audit_metadata` becomes the entry's `metadata`;
  * one `AuditEvent` per record is written in an `after_action` hook inside the
    write's transaction, so a failed entry rolls the write back.
  """
  @moduledoc tier: :public
  use Ash.Resource.Change

  alias Lagrange.Operators.Operator

  @house_work "house tenant work"

  @impl true
  def change(changeset, opts, %{actor: %Operator{}} = context) do
    if event_log?(changeset), do: changeset, else: audit(changeset, opts, context)
  end

  def change(changeset, _opts, _context), do: changeset

  @impl true
  def atomic(changeset, opts, %{actor: %Operator{}} = context) do
    if event_log?(changeset), do: {:ok, changeset}, else: audit_atomic(changeset, opts, context)
  end

  def atomic(changeset, _opts, _context), do: {:ok, changeset}

  defp event_log?(%{resource: resource}),
    do: AshEvents.EventLog in Spark.extensions(resource)

  defp audit(changeset, _opts, %{actor: operator}) do
    case reason(changeset, operator) do
      nil -> Ash.Changeset.add_error(changeset, missing_reason())
      reason -> Ash.Changeset.after_action(changeset, &record(&1, &2, operator, reason))
    end
  end

  defp audit_atomic(changeset, _opts, %{actor: operator}) do
    case reason(changeset, operator) do
      nil -> {:error, missing_reason()}
      reason -> {:ok, Ash.Changeset.after_action(changeset, &record(&1, &2, operator, reason))}
    end
  end

  defp reason(changeset, operator) do
    [
      argument_reason(changeset),
      changeset.context[:operator_reason],
      get_in(changeset.context, [:shared, :operator_reason])
    ]
    |> Enum.find_value(fn
      reason when is_binary(reason) -> if String.trim(reason) != "", do: reason
      _ -> nil
    end)
    |> Kernel.||(if house_work?(changeset, operator), do: @house_work)
  end

  defp house_work?(%{resource: Lagrange.Tenancy.Tenant, data: %{id: id}}, operator),
    do: not is_nil(id) and id == operator.house_tenant_id

  defp house_work?(changeset, operator) do
    Ash.Resource.Info.attribute(changeset.resource, :tenant_id) != nil and
      Ash.Changeset.get_attribute(changeset, :tenant_id) == operator.house_tenant_id
  end

  defp argument_reason(%{action: %{arguments: arguments}} = changeset) do
    if Enum.any?(arguments, &(&1.name == :reason)),
      do: Ash.Changeset.get_argument(changeset, :reason)
  end

  defp argument_reason(_changeset), do: nil

  defp missing_reason do
    Ash.Error.Changes.InvalidArgument.exception(
      field: :reason,
      message: "an operator write needs a reason"
    )
  end

  defp record(changeset, result, operator, reason) do
    resource = changeset.resource

    %{
      operator_id: operator.id,
      action: to_string(changeset.action.name),
      target_type: inspect(resource),
      target_id: target_id(resource, result),
      tenant_id: tenant_id(resource, result),
      reason: reason,
      metadata: metadata(changeset)
    }
    |> Lagrange.Operators.record_audit_event(authorize?: false)
    |> case do
      {:ok, _event} -> {:ok, result}
      {:error, error} -> {:error, error}
    end
  end

  # What the action adds to its entry beyond who, what and why: a change on
  # the action puts a map under `context.audit_metadata` (the revision a
  # restore brought back, the slug a delete removed).
  defp metadata(changeset) do
    case changeset.context[:audit_metadata] do
      %{} = metadata -> metadata
      _none -> nil
    end
  end

  defp target_id(resource, record) do
    resource
    |> Ash.Resource.Info.primary_key()
    |> Enum.map_join("/", &to_string(Map.get(record, &1)))
  end

  # A tenant is its own tenant; every other adopter carries `tenant_id`.
  defp tenant_id(Lagrange.Tenancy.Tenant, tenant), do: tenant.id
  #
  # A screen that selects only the fields it shows (Backpex) hands over a row
  # whose `tenant_id` was never read; the entry still names its tenant.
  defp tenant_id(_resource, record) do
    case Map.get(record, :tenant_id) do
      %Ash.NotLoaded{} ->
        case Ash.load(record, [:tenant_id], authorize?: false) do
          {:ok, loaded} -> loaded.tenant_id
          {:error, _unreadable} -> nil
        end

      tenant_id ->
        tenant_id
    end
  end
end
