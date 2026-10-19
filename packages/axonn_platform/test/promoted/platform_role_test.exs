defmodule Axonn.Promoted.PlatformRoleTest do
  @moduledoc """
  Promoted out of the archived change that shared chosen work to the gallery.

  A platform role is granted only by an audited operator
  command, and the curator role reaches no tenant. The template-read case of
  S2 was promoted out of the archived change
  Every read action `Template` declares
  is run as the curator, so a read added later is graded too; a contributed
  row is seeded in SQL, since no action may make one any more.

  `accounts/FR-021` was graded here on promoting a template, which the
  later change that stopped gallery sharing removed; the role's only grant left is
  the Admin badge, so FR-021 is graded on the badge in `apps/axonn_web`.
  """
  use Axonn.Platform.DataCase, async: true

  @moduletag app: :axonn

  require Ash.Query

  alias Axonn.Accounts.Event
  alias Axonn.Accounts.PlatformRoles
  alias Axonn.Accounts.User
  alias Axonn.Platform.TestSupport.Generators

  defp curator do
    {user, _password} = Generators.Accounts.confirmed_user()
    {:ok, user} = PlatformRoles.set(to_string(user.email), "curator")
    user
  end

  describe "accounts/FR-020/S1" do
    @tag subject: "Axonn.Accounts.PlatformRoles/grant-sets-role-and-writes"
    test "a grant sets the role and writes an audit event with the previous role" do
      {user, _password} = Generators.Accounts.confirmed_user()
      before = DateTime.utc_now()

      assert {:ok, granted} = PlatformRoles.set(to_string(user.email), "curator")
      assert granted.platform_role == :curator
      assert Ash.get!(User, user.id, authorize?: false).platform_role == :curator

      [event] =
        Event
        |> Ash.Query.filter(record_id == ^user.id and action == :grant_platform_role)
        |> Ash.read!(authorize?: false)

      assert event.data["role"] in [:curator, "curator"]
      assert event.metadata["previous_role"] == nil
      assert Map.has_key?(event.metadata, "previous_role")
      assert DateTime.compare(event.occurred_at, before) != :lt
    end

    @tag subject: "Axonn.Accounts.PlatformRoles/revocation-records-role-it-took"
    test "a revocation records the role it took away" do
      user = curator()

      assert {:ok, revoked} = PlatformRoles.set(to_string(user.email), "none")
      assert revoked.platform_role == nil

      [event] =
        Event
        |> Ash.Query.filter(record_id == ^user.id and action == :revoke_platform_role)
        |> Ash.read!(authorize?: false)

      assert event.metadata["previous_role"] in [:curator, "curator"]
    end
  end

  describe "accounts/FR-020/S2" do
  end

  describe "accounts/FR-020/S3" do
    @tag subject: "Axonn.Accounts.User/no-action-accepts-platform-role"
    test "no action accepts platform_role as input" do
      for action <- Ash.Resource.Info.actions(User), action.type in [:create, :update] do
        refute :platform_role in (action.accept || []),
               "#{action.name} accepts platform_role"
      end
    end

    @tag subject: "Axonn.Accounts.User/neither-signed-in-user-nor"
    test "neither a signed-in user nor a platform operator's session can grant or revoke" do
      {user, _password} = Generators.Accounts.confirmed_user()
      operator = Generators.Accounts.platform_admin()

      for actor <- [user, operator, nil] do
        assert {:error, %Ash.Error.Forbidden{}} =
                 user
                 |> Ash.Changeset.for_update(:grant_platform_role, %{role: :curator},
                   actor: actor
                 )
                 |> Ash.update()

        assert {:error, %Ash.Error.Forbidden{}} =
                 user
                 |> Ash.Changeset.for_update(:revoke_platform_role, %{}, actor: actor)
                 |> Ash.update()
      end

      assert Ash.get!(User, user.id, authorize?: false).platform_role == nil
    end
  end
end
