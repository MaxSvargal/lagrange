defmodule Lagrange.Tenancy.Validations.IsStranded do
  @moduledoc """
  Refuses to discard a tenant that is not wreckage, or that the actor may not
  discard, on the action so no caller can skip it (017 `FR-055`).

  The conditions (`:provisioning`, past grace, no live claim, no members) are
  evaluated by `Lagrange.Tenancy.Stranded.obstruction/1` and only reported here.

  The actor is the account that created the row or a platform actor (the
  `Lagrange.Tenancy.Workers.TenancyReconciler` sweep, an operator). A missing
  actor is refused, since the actor travels on the lifecycle event.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Tenancy.Stranded

  @impl true
  def validate(changeset, _opts, context) do
    cond do
      is_nil(context.actor) ->
        {:error, field: :id, message: "requires an actor"}

      not may_discard?(context.actor, changeset.data) ->
        {:error, field: :created_by_id, message: "belongs to another account"}

      true ->
        wreckage(changeset.data)
    end
  end

  defp may_discard?(%{platform_admin?: true}, _tenant), do: true
  defp may_discard?(%{id: id}, %{created_by_id: id}) when not is_nil(id), do: true
  defp may_discard?(_actor, _tenant), do: false

  defp wreckage(tenant) do
    case Stranded.obstruction(tenant) do
      nil -> :ok
      {field, message} -> {:error, field: field, message: message}
    end
  end
end
