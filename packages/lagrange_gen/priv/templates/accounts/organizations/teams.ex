defmodule MyApp.Accounts.Teams do
  @moduledoc """
  Organizations and who belongs to them, with the rules no page can skip:
  who may manage members, and that an organization keeps an owner.
  """

  require Ash.Query

  alias MyApp.Accounts.{Invitation, Membership, Organization, Roles}

  @owner_first "Make someone else owner first."
  @not_allowed "You are not allowed to do that."
  @days 7

  def current(user, organization_id) when is_binary(organization_id) do
    case membership(user.id, organization_id) do
      nil -> current(user, nil)
      membership -> membership
    end
  end

  def current(user, _none) do
    Membership
    |> Ash.Query.filter(user_id == ^user.id)
    |> Ash.Query.sort(used_at: :desc_nils_last, inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!(authorize?: false)
  end

  @doc "The organization a person who just signed in acts in."
  def arrive(user, invitation, new?) do
    case accept(invitation, user) do
      {:ok, membership} ->
        membership.organization_id

      _none ->
        if new? do
          {:ok, membership} = personal(user)
          membership.organization_id
        else
          case current(user, nil) do
            nil -> nil
            membership -> membership.organization_id
          end
        end
    end
  end

  def personal(user) do
    first =
      user.email |> to_string() |> String.split("@") |> hd() |> String.split(~r/[._+-]/) |> hd()

    create(user, String.capitalize(first) <> "'s team")
  end

  def create(user, name) do
    MyApp.Repo.transaction(fn ->
      with {:ok, organization} <-
             Organization
             |> Ash.Changeset.for_create(:start, %{name: name})
             |> Ash.create(authorize?: false),
           {:ok, membership} <- join(user.id, organization.id, "owner") do
        membership
      else
        {:error, error} -> MyApp.Repo.rollback(error)
      end
    end)
  end

  def memberships(user) do
    Membership
    |> Ash.Query.filter(user_id == ^user.id)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.Query.load(:organization)
    |> Ash.read!(authorize?: false)
  end

  def members(organization_id) do
    Membership
    |> Ash.Query.filter(organization_id == ^organization_id)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.Query.load(:user)
    |> Ash.read!(authorize?: false)
  end

  def invitations(organization_id) do
    Invitation
    |> Ash.Query.filter(organization_id == ^organization_id)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.load(:accepted_by)
    |> Ash.read!(authorize?: false)
  end

  def role(user_id, organization_id) do
    case membership(user_id, organization_id) do
      nil -> nil
      membership -> membership.role
    end
  end

  def switch(user, organization_id) do
    case membership(user.id, organization_id) do
      nil -> {:error, @not_allowed}
      membership -> mark_used(membership)
    end
  end

  def change_role(user, organization_id, membership_id, role) do
    owners_locked(organization_id, fn ->
      with {:ok, mine} <- manager(user, organization_id),
           {:ok, target} <- in_organization(membership_id, organization_id),
           :ok <- grantable(mine, target, role),
           :ok <- keeps_owner(target, role) do
        target
        |> Ash.Changeset.for_update(:change_role, %{role: role})
        |> Ash.update(authorize?: false)
      end
    end)
  end

  def leave(%{id: user_id} = user, organization_id, membership_id) do
    left =
      owners_locked(organization_id, fn ->
        with {:ok, %{user_id: ^user_id} = target} <-
               in_organization(membership_id, organization_id),
             :ok <- keeps_owner(target, nil) do
          Ash.destroy(target, authorize?: false)
        else
          {:ok, _someone_else} -> {:error, @not_allowed}
          {:error, _reason} = error -> error
        end
      end)

    with :ok <- left do
      if current(user, nil) == nil, do: personal(user)
      :ok
    end
  end

  def invite(user, organization_id, email, role) do
    token = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)

    with {:ok, mine} <- manager(user, organization_id),
         :ok <- grantable(mine, %{role: nil}, role),
         {:ok, _invitation} <-
           Invitation
           |> Ash.Changeset.for_create(:invite, %{
             email: email,
             role: role,
             organization_id: organization_id,
             invited_by_id: user.id,
             token_hash: hash(token),
             expires_at: DateTime.add(LagrangeApp.Clock.now(), @days, :day)
           })
           |> Ash.create(authorize?: false) do
      {:ok, token}
    else
      {:error, %{errors: _errors}} -> {:error, "Enter the email address to invite."}
      {:error, _reason} = error -> error
    end
  end

  @doc "The invitation `token` opens: `{:ok, invitation}`, or what is wrong with it."
  def invitation(token) when is_binary(token) do
    hash = hash(token)

    Invitation
    |> Ash.Query.filter(token_hash == ^hash)
    |> Ash.Query.load(:organization)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, nil} -> {:error, :invalid}
      {:ok, %{accepted_at: %DateTime{}}} -> {:error, :used}
      {:ok, invitation} -> open(invitation)
      {:error, _error} -> {:error, :invalid}
    end
  end

  def invitation(_token), do: {:error, :invalid}

  def accept(token, user) do
    with {:ok, invitation} <- invitation(token) do
      MyApp.Repo.transaction(fn ->
        with :ok <- claim(invitation, user),
             {:ok, membership} <- joined(user, invitation) do
          membership
        else
          {:error, reason} -> MyApp.Repo.rollback(reason)
        end
      end)
    end
  end

  defp claim(invitation, user) do
    now = LagrangeApp.Clock.now()

    Invitation
    |> Ash.Query.filter(id == ^invitation.id and is_nil(accepted_at) and expires_at > ^now)
    |> Ash.bulk_update(:accept, %{accepted_at: now, accepted_by_id: user.id},
      strategy: :atomic,
      authorize?: false,
      return_records?: true,
      return_errors?: true
    )
    |> case do
      %Ash.BulkResult{status: :success, records: [_claimed]} -> :ok
      _taken -> {:error, :used}
    end
  end

  defp joined(user, invitation) do
    case membership(user.id, invitation.organization_id) do
      nil -> join(user.id, invitation.organization_id, invitation.role)
      membership -> mark_used(membership)
    end
  end

  defp open(invitation) do
    if DateTime.compare(invitation.expires_at, LagrangeApp.Clock.now()) == :gt,
      do: {:ok, invitation},
      else: {:error, :expired}
  end

  defp join(user_id, organization_id, role) do
    Membership
    |> Ash.Changeset.for_create(:join, %{
      user_id: user_id,
      organization_id: organization_id,
      role: role,
      used_at: LagrangeApp.Clock.now()
    })
    |> Ash.create(authorize?: false)
  end

  defp mark_used(membership) do
    membership
    |> Ash.Changeset.for_update(:use, %{used_at: LagrangeApp.Clock.now()})
    |> Ash.update(authorize?: false)
  end

  defp membership(user_id, organization_id) do
    Membership
    |> Ash.Query.filter(user_id == ^user_id and organization_id == ^organization_id)
    |> Ash.read_one!(authorize?: false)
  end

  defp manager(user, organization_id) do
    case membership(user.id, organization_id) do
      %{role: role} = mine when role in ["owner", "admin"] -> {:ok, mine}
      _member -> {:error, @not_allowed}
    end
  end

  defp in_organization(membership_id, organization_id) do
    case Ash.get(Membership, membership_id, authorize?: false) do
      {:ok, %{organization_id: ^organization_id} = membership} -> {:ok, membership}
      _elsewhere -> {:error, @not_allowed}
    end
  end

  defp grantable(mine, target, role) do
    cond do
      role not in Roles.names() -> {:error, "Choose one of the roles listed."}
      mine.role != "owner" and "owner" in [role, target.role] -> {:error, @not_allowed}
      true -> :ok
    end
  end

  defp keeps_owner(%{role: "owner", organization_id: organization_id}, role)
       when role != "owner" do
    owners =
      Membership
      |> Ash.Query.filter(organization_id == ^organization_id and role == "owner")
      |> Ash.count!(authorize?: false)

    if owners > 1, do: :ok, else: {:error, @owner_first}
  end

  defp keeps_owner(_target, _role), do: :ok

  defp owners_locked(organization_id, fun) do
    MyApp.Repo.transaction(fn ->
      MyApp.Repo.query!(
        "select id from memberships where organization_id = $1 and role = 'owner' for update",
        [Ecto.UUID.dump!(organization_id)]
      )

      case fun.() do
        {:error, reason} -> MyApp.Repo.rollback(reason)
        result -> result
      end
    end)
    |> case do
      {:ok, result} -> result
      {:error, _reason} = error -> error
    end
  end

  defp hash(token), do: :crypto.hash(:sha256, token) |> Base.encode16(case: :lower)
end
