defmodule Lagrange.Accounts.Organization do
  @moduledoc """
  An organization's members, invitations, name and notification preferences,
  for any product (`accounts/FR-047`, `accounts/FR-048`).
  """
  @moduledoc tier: :public

  alias Lagrange.Accounts
  alias Lagrange.Product.Declaration
  alias Lagrange.Scope

  # Every function takes the scope first and reads the organization off it.
  # None passes `authorize?: false`: member reads rely on per-action bypasses.

  @doc """
  The organization's grants, oldest first.

  A grant names only a `user_id`, so a surface rendering members wants
  `organization_members/1`; this is the read the removal path uses.
  """
  @spec organization_roster(Scope.t()) :: {:ok, [Accounts.Membership.t()]} | {:error, term()}
  def organization_roster(%Scope{} = scope) do
    Accounts.organization_roster(Scope.tenant_id(scope), actor: scope.actor)
  end

  @doc """
  The organization's members, oldest grant first: each grant paired with the
  account behind it.

  Two reads rather than a `load(:user)`: the account read is
  `Lagrange.Accounts.User.for_shared_organization`, while a load would use the
  default read, which admits an account only to itself and would return `nil`
  for every member but the caller.

  `user` is `nil` only if a grant references an account the member read did
  not return; callers must handle that.
  """
  @spec organization_members(Scope.t()) ::
          {:ok, [%{membership: Accounts.Membership.t(), user: Accounts.User.t() | nil}]}
          | {:error, term()}
  def organization_members(%Scope{} = scope) do
    with {:ok, grants} <- organization_roster(scope),
         {:ok, accounts} <-
           Accounts.organization_members(Scope.tenant_id(scope), actor: scope.actor) do
      by_id = Map.new(accounts, &{&1.id, &1})

      {:ok, Enum.map(grants, &%{membership: &1, user: Map.get(by_id, &1.user_id)})}
    end
  end

  @doc """
  The invitations this organization has issued that are still outstanding:
  unaccepted and unexpired, as the action defines it.
  """
  @spec organization_invitations(Scope.t()) :: {:ok, [Accounts.Invitation.t()]} | {:error, term()}
  def organization_invitations(%Scope{} = scope) do
    Accounts.outstanding_invitations_in(Scope.tenant_id(scope), actor: scope.actor)
  end

  @doc """
  Invites an email address to the scope's organization, taken from the scope.

  Returns `{:error, :already_member}` when the address already holds a grant
  here, and `{:error, :already_invited}` when it has an outstanding invitation.
  Membership is checked first: an address can be both, and "already here" is
  the answer that ends the question.
  """
  @spec invite_member(Scope.t(), String.t()) ::
          {:ok, Accounts.Invitation.t()}
          | {:error, :already_member}
          | {:error, :already_invited}
          | {:error, term()}
  def invite_member(%Scope{} = scope, email) when is_binary(email) do
    tenant_id = Scope.tenant_id(scope)

    with {:ok, members} <- organization_members(scope),
         :ok <- refuse_if_member(members, email),
         {:ok, outstanding} <- organization_invitations(scope),
         :ok <- refuse_if_invited(outstanding, email) do
      Accounts.invite(email, tenant_id, actor: scope.actor)
    end
  end

  @doc """
  Records what this member wants to be told about.

  The holder is always the scope's actor; a preference is its holder's own.
  A subject the product does not declare (`Declaration.subject_names/0`) is
  refused with `:undeclared_subject` before it reaches the resource.
  """
  @spec set_notification_preference(Scope.t(), atom(), String.t() | nil, boolean()) ::
          {:ok, Accounts.NotificationPreference.t()}
          | {:error, :undeclared_subject}
          | {:error, term()}
  def set_notification_preference(%Scope{} = scope, subject, project_ref, enabled)
      when is_atom(subject) and (is_nil(project_ref) or is_binary(project_ref)) and
             is_boolean(enabled) do
    if subject in Declaration.subject_names(),
      do: write_preference(scope, subject, project_ref, enabled),
      else: {:error, :undeclared_subject}
  end

  defp write_preference(scope, subject, project_ref, enabled) do
    Accounts.set_notification_preference(
      %{
        user_id: scope.actor.id,
        tenant_id: Scope.tenant_id(scope),
        subject: subject,
        subject_ref: project_ref,
        enabled: enabled
      },
      actor: scope.actor
    )
  end

  defp refuse_if_invited(outstanding, email) do
    if Enum.any?(outstanding, &same_address?(&1.email, email)) do
      {:error, :already_invited}
    else
      :ok
    end
  end

  # A `nil` user cannot match, so the invitation proceeds: an extra invitation
  # is the cheaper failure.
  defp refuse_if_member(members, email) do
    if Enum.any?(members, fn %{user: user} -> user && same_address?(user.email, email) end) do
      {:error, :already_member}
    else
      :ok
    end
  end

  # Compares a stored `Ash.CiString` with a typed plain string, ignoring case
  # and surrounding whitespace.
  defp same_address?(stored, typed), do: normalize_address(stored) == normalize_address(typed)

  defp normalize_address(address),
    do: address |> to_string() |> String.trim() |> String.downcase()
end
