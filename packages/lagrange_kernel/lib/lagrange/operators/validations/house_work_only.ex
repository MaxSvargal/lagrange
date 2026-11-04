defmodule Lagrange.Operators.Validations.HouseWorkOnly do
  @moduledoc """
  Refuses work an operator admits under any tenant but its own house tenant.

  A validation, not a policy: the operator bypass authorizes before any policy
  below it is read, and validations run whatever the policy outcome. For any
  actor but an `%Lagrange.Operators.Operator{}` it passes.

  `field:` names the attribute holding the tenant: `tenant_id` on an agent
  run, `owner_ref` (the tenant id as a string) on a deployment.
  """
  @moduledoc tier: :public
  use Ash.Resource.Validation

  alias Lagrange.Operators.Operator

  @impl true
  def init(opts) do
    case Keyword.fetch(opts, :field) do
      {:ok, field} when is_atom(field) -> {:ok, opts}
      _other -> {:error, "field is required"}
    end
  end

  @impl true
  def validate(changeset, opts, %{actor: %Operator{house_tenant_id: house_tenant_id}}) do
    field = Keyword.fetch!(opts, :field)

    case Ash.Changeset.get_attribute(changeset, field) do
      value when not is_nil(value) and is_binary(house_tenant_id) ->
        if to_string(value) == house_tenant_id, do: :ok, else: refuse(field)

      _other ->
        refuse(field)
    end
  end

  def validate(_changeset, _opts, _context), do: :ok

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp refuse(field) do
    {:error,
     field: field, message: "an operator can start work only in the platform's house tenant"}
  end
end
