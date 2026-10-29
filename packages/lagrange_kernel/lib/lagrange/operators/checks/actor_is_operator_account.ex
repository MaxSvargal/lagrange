defmodule Lagrange.Operators.Checks.ActorIsOperatorAccount do
  @moduledoc """
  Passes for an operator's studio account working in that operator's house
  tenant, while the operator is enabled.

  Decided by the record kind and a database read, never by a key the actor
  carries: the actor must be an `Lagrange.Accounts.User` read from the database
  with `operator_id` set, and that operator must be enabled and link the
  scope's tenant as its house.
  """
  use Ash.Policy.SimpleCheck

  require Ash.Query

  alias Lagrange.Operators.Operator

  @impl true
  def describe(_opts), do: "actor is an enabled operator's studio account in its house tenant"

  @impl true
  def match?(actor, context, _opts), do: holds?(actor, tenant_of(context))

  @doc """
  Whether `actor` is an enabled operator's studio account and `tenant_id`
  that operator's house tenant. What the policy asks, for a caller that must
  know before it starts writing.
  """
  @spec holds?(term(), term()) :: boolean()
  def holds?(
        %Lagrange.Accounts.User{
          operator_id: operator_id,
          __meta__: %Ecto.Schema.Metadata{state: :loaded}
        },
        tenant_id
      )
      when is_binary(operator_id) and is_binary(tenant_id) do
    Operator
    |> Ash.Query.filter(
      id == ^operator_id and is_nil(disabled_at) and house_tenant_id == ^tenant_id
    )
    |> Ash.exists?(authorize?: false)
  end

  def holds?(_actor, _tenant_id), do: false

  @doc "The operator id of a studio account actor, or nil."
  @spec operator_id(term()) :: Ash.UUID.t() | nil
  def operator_id(%Lagrange.Accounts.User{operator_id: operator_id}), do: operator_id
  def operator_id(_actor), do: nil

  defp tenant_of(context) do
    subject =
      Map.get(context, :changeset) || Map.get(context, :query) ||
        Map.get(context, :action_input)

    case subject do
      %{context: %{tenant_id: tenant_id}} when is_binary(tenant_id) -> tenant_id
      %{tenant: tenant_id} when is_binary(tenant_id) -> tenant_id
      _other -> nil
    end
  end
end
