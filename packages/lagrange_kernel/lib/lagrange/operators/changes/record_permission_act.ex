defmodule Lagrange.Operators.Changes.RecordPermissionAct do
  @moduledoc """
  Writes the audit entry for a grant or revoke of an operator permission
  (`operators/FR-012`), in the action's transaction: the acting operator
  when there is one, else the operator itself (a release command), the
  operator acted on as target, the permission and the `reason` argument.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Operators.Operator

  @impl true
  def change(changeset, opts, context) do
    permission = Keyword.fetch!(opts, :permission)
    reason = Ash.Changeset.get_argument(changeset, :reason)

    Ash.Changeset.after_action(changeset, fn changeset, operator ->
      actor_id =
        case context.actor do
          %Operator{id: id} -> id
          _release -> operator.id
        end

      Lagrange.Operators.record_audit_event(
        %{
          operator_id: actor_id,
          action: to_string(changeset.action.name),
          target_type: "operator",
          target_id: to_string(operator.id),
          reason: reason,
          metadata: %{"permission" => to_string(permission)}
        },
        authorize?: false
      )
      |> case do
        {:ok, _event} -> {:ok, operator}
        {:error, error} -> {:error, error}
      end
    end)
  end
end
