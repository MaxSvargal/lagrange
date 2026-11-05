defmodule Lagrange.Accounts.Checks.ProductAllows do
  @moduledoc """
  A platform member check, then the product's authority (`accounts/FR-056`).

      authorize_if({ProductAllows, member: ActorIsOrganizationMember})

  The `member:` check runs first; only when it passes is
  `Lagrange.Accounts.Authority.allow?/4` asked, so a non-member is refused by
  the platform's own path and the authority never sees one. The organization
  is read where the member check reads it: the changeset's `tenant_id`
  attribute, the persisted row's `tenant_id`, or the query's `tenant_id`
  argument, else the scope's organization for a read that takes none. A
  withdrawal of the actor's own membership is never asked
  (`accounts/FR-056/S3`).
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.Accounts.Authority
  alias Lagrange.Accounts.Membership
  alias Lagrange.Accounts.User

  @impl true
  def describe(opts),
    do: "#{opts[:member].describe(opts)}, and the product's authority allows it"

  @impl true
  def match?(%User{} = actor, context, opts) do
    member = Keyword.fetch!(opts, :member)

    member.match?(actor, context, opts) and allowed?(actor, context)
  end

  def match?(_actor, _context, _opts), do: false

  defp allowed?(%User{id: id}, %{subject: %Ash.Changeset{data: %Membership{user_id: id}}}),
    do: true

  defp allowed?(actor, %{subject: subject, resource: resource}) do
    case organization(subject) do
      tenant_id when is_binary(tenant_id) ->
        Authority.allow?(actor, tenant_id, subject.action.name, target(subject, resource))

      _none ->
        false
    end
  end

  defp organization(%Ash.Query{} = query),
    do: Ash.Query.get_argument(query, :tenant_id) || query.context[:tenant_id]

  defp organization(%Ash.Changeset{action_type: :create} = changeset),
    do: Ash.Changeset.get_attribute(changeset, :tenant_id)

  defp organization(%Ash.Changeset{data: %{tenant_id: tenant_id}}), do: tenant_id
  defp organization(_subject), do: nil

  defp target(%Ash.Changeset{action_type: type, data: data}, _resource)
       when type in [:update, :destroy],
       do: data

  defp target(_subject, resource), do: resource
end
