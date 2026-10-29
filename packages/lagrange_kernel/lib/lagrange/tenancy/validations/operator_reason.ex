defmodule Lagrange.Tenancy.Validations.OperatorReason do
  @moduledoc """
  An operator's lifecycle change carries a reason. The system actor needs none.

  The operator audit would also refuse, but this error names the action's
  `reason` field, which the admin form shows.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, context) do
    if Lagrange.Resource.operator?(Map.get(context, :actor)),
      do: reason(changeset),
      else: :ok
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp reason(changeset) do
    case Ash.Changeset.get_argument(changeset, :reason) do
      reason when is_binary(reason) ->
        if String.trim(reason) == "", do: missing(), else: :ok

      _ ->
        missing()
    end
  end

  defp missing, do: {:error, field: :reason, message: "say why, for the tenant's history"}
end
