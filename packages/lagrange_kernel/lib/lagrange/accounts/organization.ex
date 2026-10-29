defmodule Lagrange.Accounts.Organization do
  @moduledoc """
  An organization's members, invitations, name and notification preferences,
  for any product (`accounts/FR-047`, `accounts/FR-048`).
  """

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
  Renames the scope's organization (`studio/FR-026`). Any member may.

  Refuses with the name's refusal (`:name_required`, `:name_too_long`,
  `:name_invalid_characters`), or `:name_taken` when its founder already has an
  organization of that name.
  """
  @spec rename_organization(Scope.t(), String.t()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, atom()} | {:error, term()}
  def rename_organization(%Scope{} = scope, name) when is_binary(name) do
    with {:ok, name} <- Lagrange.Tenancy.TenantName.validate(name) do
      scope.tenant
      |> Lagrange.Tenancy.rename_tenant(name, scope: scope)
      |> name_taken()
    end
  end

  defp name_taken({:error, %Ash.Error.Invalid{errors: errors}} = error) do
    if Enum.any?(errors, &unique_violation?/1),
      do: {:error, :name_taken},
      else: error
  end

  defp name_taken(result), do: result

  defp unique_violation?(%Ash.Error.Changes.InvalidAttribute{private_vars: vars})
       when is_list(vars),
       do: vars[:constraint_type] == :unique

  defp unique_violation?(_error), do: false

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
  Ends one member\'s access to the scope\'s organization.

  Removal ends a grant; it deletes no person, account or work.

  The membership is fetched through the roster, so a grant in another
  organization refuses like one that never existed. Self-removal is allowed;
  confirming it is the surface\'s job.
  """
  @spec remove_member(Scope.t(), String.t()) :: :ok | {:error, :not_found} | {:error, term()}
  def remove_member(%Scope{} = scope, membership_id) when is_binary(membership_id) do
    with {:ok, roster} <- organization_roster(scope),
         {:ok, membership} <- fetch_membership(roster, membership_id) do
      Accounts.withdraw_membership(membership, actor: scope.actor)
    end
  end

  @doc """
  What this member asked to be told about by email in the scope's
  organization, as `%{subject => enabled}`.

  `project_ref` selects the rows: a project id on the project surface, `nil`
  on the organization one.

  An unreadable list returns `%{}` rather than an error: every caller is a
  render, and an absent preference already means off.
  """
  @spec notification_preferences(Scope.t(), String.t() | nil) :: %{atom() => boolean()}
  def notification_preferences(%Scope{} = scope, project_ref)
      when is_nil(project_ref) or is_binary(project_ref) do
    case Accounts.notification_preferences_in(Scope.tenant_id(scope), actor: scope.actor) do
      {:ok, preferences} ->
        preferences
        |> Enum.filter(&(&1.subject_ref == project_ref and &1.channel == :email))
        |> Map.new(&{&1.subject, &1.enabled})

      {:error, _unreadable} ->
        %{}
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

  defp fetch_membership(roster, membership_id) do
    case Enum.find(roster, &(&1.id == membership_id)) do
      nil -> {:error, :not_found}
      membership -> {:ok, membership}
    end
  end
end
