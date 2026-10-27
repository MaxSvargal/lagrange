defmodule LagrangeGen.Accounts.TeamSources do
  @moduledoc """
  The modules `LagrangeGen.Accounts` writes into an application whose people
  belong to organizations (`design/FR-337`, `design/FR-338`), spelled for an
  application named `my_app`.
  """

  def organization do
    ~S'''
    defmodule MyApp.Accounts.Organization do
      @moduledoc "A team whose members share its records (`design/FR-337`)."

      use Ash.Resource,
        otp_app: :my_app,
        domain: MyApp.Accounts,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer]

      postgres do
        table "organizations"
        repo MyApp.Repo
      end

      actions do
        defaults [:read]

        create :start do
          description "Starts an organization."
          accept [:name]
        end
      end

      policies do
        policy action_type(:read) do
          authorize_if expr(exists(memberships, user_id == ^actor(:id)))
        end
      end

      attributes do
        uuid_primary_key :id

        attribute :name, :string do
          allow_nil? false
          public? true
          constraints max_length: 120, trim?: true
        end

        create_timestamp :inserted_at
        update_timestamp :updated_at
      end

      relationships do
        has_many :memberships, MyApp.Accounts.Membership
      end
    end
    '''
  end

  def membership do
    ~S'''
    defmodule MyApp.Accounts.Membership do
      @moduledoc "A person's place in an organization, with their role (`design/FR-337`)."

      use Ash.Resource,
        otp_app: :my_app,
        domain: MyApp.Accounts,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer]

      postgres do
        table "memberships"
        repo MyApp.Repo
      end

      actions do
        defaults [:read, :destroy]

        create :join do
          description "Adds a person to an organization with a role."
          accept [:user_id, :organization_id, :role, :used_at]
        end

        update :change_role do
          description "Gives a member another role."
          accept [:role]
        end

        update :use do
          description "Records that the person switched to this organization."
          accept [:used_at]
        end
      end

      policies do
        policy action_type(:read) do
          authorize_if expr(user_id == ^actor(:id))
        end
      end

      attributes do
        uuid_primary_key :id

        attribute :role, :string do
          allow_nil? false
          public? true
        end

        attribute :used_at, :utc_datetime_usec do
          public? true
        end

        create_timestamp :inserted_at
        update_timestamp :updated_at
      end

      relationships do
        belongs_to :user, MyApp.Accounts.User do
          allow_nil? false
          public? true
        end

        belongs_to :organization, MyApp.Accounts.Organization do
          allow_nil? false
          public? true
        end
      end

      identities do
        identity :one_per_person, [:user_id, :organization_id]
      end
    end
    '''
  end

  def invitation do
    ~S'''
    defmodule MyApp.Accounts.Invitation do
      @moduledoc """
      A link that joins an organization. Only the token's SHA-256 is kept;
      the link is shown once, to the person who invited (`design/FR-337`).
      """

      use Ash.Resource,
        otp_app: :my_app,
        domain: MyApp.Accounts,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer]

      postgres do
        table "invitations"
        repo MyApp.Repo
      end

      actions do
        defaults [:read]

        create :invite do
          description "Invites an email address to an organization with a role."
          accept [:email, :role, :organization_id, :invited_by_id, :token_hash, :expires_at]
        end

        update :accept do
          description "Marks the invitation used by the person who accepted it."
          accept [:accepted_at, :accepted_by_id]
        end
      end

      policies do
        policy action_type(:read) do
          authorize_if expr(exists(organization.memberships, user_id == ^actor(:id) and role in ["owner", "admin"]))
        end
      end

      attributes do
        uuid_primary_key :id

        attribute :email, :ci_string do
          allow_nil? false
          public? true
        end

        attribute :role, :string do
          allow_nil? false
          public? true
        end

        attribute :token_hash, :string do
          allow_nil? false
          sensitive? true
        end

        attribute :expires_at, :utc_datetime_usec do
          allow_nil? false
          public? true
        end

        attribute :accepted_at, :utc_datetime_usec, public?: true

        create_timestamp :inserted_at
      end

      relationships do
        belongs_to :organization, MyApp.Accounts.Organization, allow_nil?: false, public?: true
        belongs_to :invited_by, MyApp.Accounts.User, allow_nil?: false, public?: true
        belongs_to :accepted_by, MyApp.Accounts.User, public?: true
      end

      identities do
        identity :unique_token, [:token_hash]
      end
    end
    '''
  end

  def teams do
    ~S'''
    defmodule MyApp.Accounts.Teams do
      @moduledoc """
      Organizations and who belongs to them, with the rules no page can skip:
      who may manage members, and that an organization keeps an owner
      (`design/FR-337`, `design/FR-338`).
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
        first = user.email |> to_string() |> String.split("@") |> hd() |> String.split(~r/[._+-]/) |> hd()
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
            with {:ok, %{user_id: ^user_id} = target} <- in_organization(membership_id, organization_id),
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

      defp keeps_owner(%{role: "owner", organization_id: organization_id}, role) when role != "owner" do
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
    '''
  end

  @doc "`MyApp.Accounts.Roles`, from the matrix `roles` (role => `:all` or slugs) over the `scoped` operations."
  def roles(roles, scoped) do
    matrix =
      Enum.map_join(roles, ",\n", fn
        {role, :all} -> ~s(    "#{role}" => :all)
        {role, slugs} -> ~s(    "#{role}" => #{inspect(Enum.map(slugs, &String.to_atom/1))})
      end)

    names = roles |> Enum.map(&elem(&1, 0)) |> inspect()

    """
    defmodule MyApp.Accounts.Roles do
      @moduledoc \"\"\"
      What each role may run, from the plan's matrix (`design/FR-338`). The
      resources' policies enforce it; a page reads it only to hide what a
      person could not run.
      \"\"\"

      @matrix %{
    #{matrix}
      }
      @scoped #{inspect(Enum.map(scoped, &String.to_atom/1))}

      def names, do: #{names}

      def allowed?(%{role: role}, operation), do: allowed?(role, operation)

      def allowed?(role, operation) do
        not Enum.member?(@scoped, operation) or
          case Map.get(@matrix, role) do
            :all -> true
            nil -> false
            slugs -> operation in slugs
          end
      end
    end
    """
  end

  def member_check do
    ~S'''
    defmodule MyApp.Accounts.Checks.Member do
      @moduledoc "The actor belongs to the organization the request is for (`design/FR-337`)."

      use Ash.Policy.SimpleCheck

      @impl true
      def describe(_opts), do: "the actor is a member of the tenant organization"

      @impl true
      def match?(%{id: user_id}, %{subject: %{tenant: organization}}, _opts) when is_binary(organization),
        do: MyApp.Accounts.Teams.role(user_id, organization) != nil

      def match?(_actor, _context, _opts), do: false
    end
    '''
  end

  def role_check do
    ~S'''
    defmodule MyApp.Accounts.Checks.Role do
      @moduledoc "The actor's role in the tenant organization may run the operation (`design/FR-338`)."

      use Ash.Policy.SimpleCheck

      @impl true
      def describe(opts), do: "the actor's role may run #{opts[:operation]}"

      @impl true
      def match?(%{id: user_id}, %{subject: %{tenant: organization}}, opts) when is_binary(organization) do
        case MyApp.Accounts.Teams.role(user_id, organization) do
          nil -> false
          role -> MyApp.Accounts.Roles.allowed?(role, opts[:operation])
        end
      end

      def match?(_actor, _context, _opts), do: false
    end
    '''
  end

  def organization_controller do
    ~S'''
    defmodule MyAppWeb.OrganizationController do
      use MyAppWeb, :controller

      alias MyApp.Accounts.Teams

      def index(conn, _params), do: signed_in(conn, &page(&1, &2, []))

      def create(conn, params) do
        signed_in(conn, fn conn, who ->
          case Teams.create(who.user, String.trim(to_string(params["name"]))) do
            {:ok, membership} ->
              conn |> put_session(:organization_id, membership.organization_id) |> redirect(to: "/")

            {:error, _error} ->
              page(conn, who, ["Give the organization a name."])
          end
        end)
      end

      def switch(conn, %{"id" => id}) do
        signed_in(conn, fn conn, who ->
          case Teams.switch(who.user, id) do
            {:ok, membership} ->
              conn |> put_session(:organization_id, membership.organization_id) |> redirect(to: "/")

            {:error, message} ->
              page(conn, who, [message])
          end
        end)
      end

      defp page(conn, who, errors) do
        render(conn, :index,
          memberships: Teams.memberships(who.user),
          current: who.organization_id,
          errors: errors
        )
      end

      defp signed_in(conn, act) do
        case conn.assigns.who do
          %{user: %{}} = who -> act.(conn, who)
          _visitor -> redirect(conn, to: "/sign-in")
        end
      end
    end
    '''
  end

  def organization_html do
    ~S'''
    defmodule MyAppWeb.OrganizationHTML do
      use MyAppWeb, :html

      def index(assigns) do
        ~H"""
        <main data-generated="organizations" style="max-width:40rem;margin:2rem auto;padding:0 1rem">
          <h1>Organizations</h1>
          <MyAppWeb.AuthHTML.errors errors={@errors} />
          <ul style="list-style:none;padding:0">
            <li :for={membership <- @memberships} id={"organization-#{membership.organization_id}"} style="display:flex;gap:1rem;align-items:center;padding:.5rem 0">
              <strong>{membership.organization.name}</strong>
              <span>{membership.role}</span>
              <span :if={membership.organization_id == @current}>Current</span>
              <form :if={membership.organization_id != @current} method="post" action={"/organizations/#{membership.organization_id}/switch"}>
                <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                <button type="submit">Switch</button>
              </form>
            </li>
          </ul>
          <form id="new-organization" method="post" action="/organizations" style="display:grid;gap:.5rem;max-width:24rem">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <label for="organization-name">Name</label>
            <input id="organization-name" name="name" />
            <button type="submit">Create organization</button>
          </form>
        </main>
        """
      end
    end
    '''
  end

  def member_controller do
    ~S'''
    defmodule MyAppWeb.MemberController do
      use MyAppWeb, :controller

      alias MyApp.Accounts.Teams

      def index(conn, _params), do: member(conn, &page(&1, &2, []))

      def invite(conn, params) do
        member(conn, fn conn, who ->
          email = String.trim(to_string(params["email"]))

          case Teams.invite(who.user, who.organization_id, email, to_string(params["role"])) do
            {:ok, token} -> page(conn, who, [], %{email: email, link: MyAppWeb.Endpoint.url() <> "/invitations/" <> token})
            {:error, message} -> page(conn, who, [message])
          end
        end)
      end

      def role(conn, %{"id" => id} = params) do
        member(conn, fn conn, who ->
          case Teams.change_role(who.user, who.organization_id, id, to_string(params["role"])) do
            {:ok, _membership} -> redirect(conn, to: "/members")
            {:error, message} when is_binary(message) -> page(conn, who, [message])
            {:error, _error} -> page(conn, who, ["This could not be saved. Please try again."])
          end
        end)
      end

      def leave(conn, %{"id" => id}) do
        member(conn, fn conn, who ->
          case Teams.leave(who.user, who.organization_id, id) do
            :ok -> conn |> delete_session(:organization_id) |> redirect(to: "/")
            {:error, message} when is_binary(message) -> page(conn, who, [message])
            {:error, _error} -> page(conn, who, ["This could not be saved. Please try again."])
          end
        end)
      end

      defp page(conn, who, errors, invited \\ nil) do
        manager? = who.role in ["owner", "admin"]

        render(conn, :index,
          who: who,
          members: Teams.members(who.organization_id),
          invitations: if(manager?, do: Teams.invitations(who.organization_id), else: []),
          manager?: manager?,
          roles: if(who.role == "owner", do: MyApp.Accounts.Roles.names(), else: MyApp.Accounts.Roles.names() -- ["owner"]),
          invited: invited,
          errors: errors
        )
      end

      defp member(conn, act) do
        case conn.assigns.who do
          %{user: %{}, organization_id: organization} = who when is_binary(organization) -> act.(conn, who)
          _visitor -> redirect(conn, to: "/sign-in")
        end
      end
    end
    '''
  end

  def member_html do
    ~S'''
    defmodule MyAppWeb.MemberHTML do
      use MyAppWeb, :html

      def index(assigns) do
        ~H"""
        <main data-generated="members" style="max-width:48rem;margin:2rem auto;padding:0 1rem">
          <h1>Members</h1>
          <MyAppWeb.AuthHTML.errors errors={@errors} />
          <ul style="list-style:none;padding:0">
            <li :for={membership <- @members} id={"member-#{membership.id}"} style="display:flex;gap:1rem;align-items:center;flex-wrap:wrap;padding:.5rem 0">
              <strong>{membership.user.email}</strong>
              <span>{membership.role}</span>
              <form :if={@manager?} method="post" action={"/members/#{membership.id}/role"}>
                <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                <label for={"role-#{membership.id}"}>Role</label>
                <select id={"role-#{membership.id}"} name="role">
                  <option :for={role <- @roles} value={role} selected={role == membership.role}>{role}</option>
                </select>
                <button type="submit">Change role</button>
              </form>
              <form :if={membership.user_id == @who.user.id} method="post" action={"/members/#{membership.id}/leave"}>
                <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                <button type="submit">Leave organization</button>
              </form>
            </li>
          </ul>
          <section :if={@manager?}>
            <h2>Invite someone</h2>
            <div :if={@invited} data-generated="invitation-link">
              <p>Send this link to {@invited.email}. It works once, for 7 days.</p>
              <input readonly value={@invited.link} style="width:100%" />
            </div>
            <form id="invite" method="post" action="/members/invite" style="display:grid;gap:.5rem;max-width:24rem">
              <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
              <label for="invite-email">Email</label>
              <input id="invite-email" type="email" name="email" />
              <label for="invite-role">Role</label>
              <select id="invite-role" name="role">
                <option :for={role <- @roles} value={role} selected={role == "member"}>{role}</option>
              </select>
              <button type="submit">Invite</button>
            </form>
            <ul :if={@invitations != []} style="list-style:none;padding:0">
              <li :for={invitation <- @invitations}>
                {invitation.email} ({invitation.role}): {state(invitation)}
              </li>
            </ul>
          </section>
        </main>
        """
      end

      defp state(%{accepted_by: %{email: email}}), do: "accepted by #{email}"
      defp state(%{accepted_at: %DateTime{}}), do: "accepted"

      defp state(invitation) do
        if DateTime.compare(invitation.expires_at, LagrangeApp.Clock.now()) == :gt,
          do: "waiting",
          else: "expired"
      end
    end
    '''
  end

  def invitation_controller do
    ~S'''
    defmodule MyAppWeb.InvitationController do
      use MyAppWeb, :controller

      alias MyApp.Accounts.Teams

      def show(conn, %{"token" => token}) do
        case {Teams.invitation(token), conn.assigns.who} do
          {{:ok, invitation}, %{user: %{}}} ->
            render(conn, :show, state: :join, invitation: invitation, token: token)

          {{:ok, invitation}, _visitor} ->
            conn
            |> put_session(:invitation, token)
            |> render(:show, state: :open, invitation: invitation, token: token)

          {{:error, state}, _who} ->
            render(conn, :show, state: state, invitation: nil, token: token)
        end
      end

      def accept(conn, %{"token" => token} = params) do
        with %{user: %{} = user} <- conn.assigns.who,
             {:ok, membership} <- Teams.accept(token, user) do
          conn |> put_session(:organization_id, membership.organization_id) |> redirect(to: "/")
        else
          {:error, state} when state in [:expired, :used] ->
            render(conn, :show, state: state, invitation: nil, token: token)

          {:error, _error} ->
            render(conn, :show, state: :invalid, invitation: nil, token: token)

          _visitor ->
            show(conn, params)
        end
      end
    end
    '''
  end

  def invitation_html do
    ~S'''
    defmodule MyAppWeb.InvitationHTML do
      use MyAppWeb, :html

      def show(assigns) do
        ~H"""
        <main data-generated="invitation" style="max-width:32rem;margin:3rem auto;padding:0 1rem">
          <%= case @state do %>
            <% :join -> %>
              <h1>Join {@invitation.organization.name}</h1>
              <form id="join" method="post" action={"/invitations/#{@token}"}>
                <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                <button type="submit">Join</button>
              </form>
            <% :open -> %>
              <h1>Join {@invitation.organization.name}</h1>
              <p>Create an account or sign in to accept the invitation.</p>
              <p><a href="/sign-up">Sign up</a> or <a href="/sign-in">Sign in</a></p>
            <% :expired -> %>
              <h1>This invitation expired</h1>
              <p>Ask whoever invited you to send a new one.</p>
            <% :used -> %>
              <h1>This invitation was already used</h1>
              <p>Ask whoever invited you to send a new one.</p>
            <% _invalid -> %>
              <h1>This invitation link is not valid</h1>
              <p>Ask whoever invited you to send a new one.</p>
          <% end %>
        </main>
        """
      end
    end
    '''
  end

  def routes do
    """

        get "/organizations", OrganizationController, :index
        post "/organizations", OrganizationController, :create
        post "/organizations/:id/switch", OrganizationController, :switch
        get "/members", MemberController, :index
        post "/members/invite", MemberController, :invite
        post "/members/:id/role", MemberController, :role
        post "/members/:id/leave", MemberController, :leave
        get "/invitations/:token", InvitationController, :show
        post "/invitations/:token", InvitationController, :accept\
    """
  end
end
