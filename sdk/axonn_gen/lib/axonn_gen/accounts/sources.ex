defmodule AxonnGen.Accounts.Sources do
  @moduledoc """
  The modules `AxonnGen.Accounts` writes into an application people sign in
  to (`design/FR-336`), spelled for an application named `my_app`.
  """

  @doc "The accounts domain, naming `resources`."
  def domain(resources) do
    """
    defmodule MyApp.Accounts do
      @moduledoc "The people who sign in, their sessions and their organizations (`design/FR-336`)."

      use Ash.Domain, otp_app: :my_app

      resources do
    #{Enum.map_join(resources, "\n", &"    resource MyApp.Accounts.#{&1}")}
      end
    end
    """
  end

  def user do
    ~S'''
    defmodule MyApp.Accounts.User do
      @moduledoc "A person who signs in with an email and a password (`design/FR-336`)."

      use Ash.Resource,
        otp_app: :my_app,
        domain: MyApp.Accounts,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [AshAuthentication]

      authentication do
        tokens do
          enabled? true
          token_resource MyApp.Accounts.Token
          signing_secret MyApp.Accounts.Secrets
          store_all_tokens? true
          require_token_presence_for_authentication? true
        end

        add_ons do
          log_out_everywhere do
            apply_on_password_change? true
          end
        end

        strategies do
          password :password do
            identity_field :email
            hash_provider AshAuthentication.BcryptProvider
            confirmation_required? false
            registration_enabled? true
          end
        end
      end

      postgres do
        table "users"
        repo MyApp.Repo
      end

      actions do
        defaults [:read]

        read :get_by_subject do
          description "Get a user by the subject claim in a JWT."
          argument :subject, :string, allow_nil?: false
          get? true
          prepare AshAuthentication.Preparations.FilterBySubject
        end

        read :sign_in_with_password do
          description "Attempt to sign in using an email and password."
          get? true

          argument :email, :ci_string do
            allow_nil? false
          end

          argument :password, :string do
            allow_nil? false
            sensitive? true
          end

          prepare AshAuthentication.Strategy.Password.SignInPreparation

          metadata :token, :string do
            allow_nil? false
          end
        end

        create :register_with_password do
          description "Register a new user with an email and password."

          argument :email, :ci_string do
            allow_nil? false
          end

          argument :password, :string do
            allow_nil? false
            constraints min_length: 8
            sensitive? true
          end

          validate match(:email, ~r/^[^\s@]+@[^\s@]+$/), message: "must be an email address"
          change set_attribute(:email, arg(:email))
          change AshAuthentication.Strategy.Password.HashPasswordChange
          change AshAuthentication.GenerateTokenChange

          metadata :token, :string do
            allow_nil? false
          end
        end

        update :set_password do
          description "The owner sets a person's password; their other sessions end."
          require_atomic? false

          argument :password, :string do
            allow_nil? false
            constraints min_length: 8
            sensitive? true
          end

          change {AshAuthentication.Strategy.Password.HashPasswordChange, strategy_name: :password}
        end
      end

      policies do
        bypass AshAuthentication.Checks.AshAuthenticationInteraction do
          authorize_if always()
        end

        policy action_type(:read) do
          authorize_if context_equals(:owner_area, true)
          authorize_if expr(id == ^actor(:id))
        end

        policy action(:set_password) do
          authorize_if context_equals(:owner_area, true)
        end
      end

      attributes do
        uuid_primary_key :id

        attribute :email, :ci_string do
          allow_nil? false
          public? true
        end

        attribute :hashed_password, :string do
          allow_nil? false
          sensitive? true
        end

        create_timestamp :inserted_at
        update_timestamp :updated_at
      end

      identities do
        identity :unique_email, [:email]
      end
    end
    '''
  end

  def token do
    ~S'''
    defmodule MyApp.Accounts.Token do
      @moduledoc "A signed-in session's token, stored so signing out ends it (`design/FR-336`)."

      use Ash.Resource,
        otp_app: :my_app,
        domain: MyApp.Accounts,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [AshAuthentication.TokenResource]

      postgres do
        table "tokens"
        repo MyApp.Repo
      end

      actions do
        defaults [:read]
      end

      policies do
        bypass AshAuthentication.Checks.AshAuthenticationInteraction do
          authorize_if always()
        end
      end
    end
    '''
  end

  def secrets do
    ~S'''
    defmodule MyApp.Accounts.Secrets do
      @moduledoc """
      The key session tokens are signed with: `TOKEN_SIGNING_SECRET` when it
      is set, otherwise one derived from the endpoint's `secret_key_base`.
      """

      use AshAuthentication.Secret

      def secret_for([:authentication, :tokens, :signing_secret], MyApp.Accounts.User, _opts, _context) do
        case Application.get_env(:my_app, :token_signing_secret) do
          secret when is_binary(secret) and byte_size(secret) >= 32 ->
            {:ok, secret}

          _unset ->
            base = MyAppWeb.Endpoint.config(:secret_key_base)
            {:ok, Base.encode64(Plug.Crypto.KeyGenerator.generate(base, "account tokens"))}
        end
      end
    end
    '''
  end

  def limiter do
    ~S'''
    defmodule MyApp.Accounts.Limiter do
      @moduledoc """
      Slows password guessing: past 5 attempts for one email, or 20 from one
      address, in a window, the next attempt says how long to wait. Nothing
      is locked (`design/FR-336`).
      """

      use GenServer

      @table __MODULE__
      @limits %{email: 5, address: 20}

      def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

      @doc "Counts an attempt against each of `keys`: `:ok`, or `{:wait, seconds}` and nothing counted."
      def hit(keys) do
        now = now()
        counted = Enum.map(keys, &count(&1, now))

        case counted |> Enum.map(&wait(&1, now)) |> Enum.max(fn -> 0 end) do
          0 ->
            :ok

          seconds ->
            refund(keys)
            {:wait, seconds}
        end
      end

      @doc "Takes back the attempt `hit/1` counted against each of `keys`."
      def refund(keys) do
        for key <- keys, do: :ets.update_counter(@table, key, {2, -1, 0, 0}, {key, 0, now()})
        :ok
      end

      @doc "Forgets the attempts counted against `key`."
      def forget(key), do: :ets.delete(@table, key)

      def clear, do: :ets.delete_all_objects(@table)

      def message(seconds),
        do: "Too many attempts. Try again in #{seconds} #{if seconds == 1, do: "second", else: "seconds"}."

      @impl true
      def init(nil) do
        :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])
        {:ok, nil}
      end

      defp count({kind, _value} = key, now) do
        since = now - window()
        :ets.select_replace(@table, [{{key, :_, :"$1"}, [{:"=<", :"$1", since}], [{{{:const, key}, 0, now}}]}])
        count = :ets.update_counter(@table, key, {2, 1}, {key, 0, now})
        [{^key, _count, started}] = :ets.lookup(@table, key)
        {count > :erlang.map_get(kind, @limits), started}
      end

      defp wait({false, _started}, _now), do: 0
      defp wait({true, started}, now), do: max(div(started + window() - now + 999, 1000), 1)

      defp window, do: Keyword.get(Application.get_env(:my_app, __MODULE__, []), :window_ms, 60_000)

      defp now, do: System.monotonic_time(:millisecond)
    end
    '''
  end

  @doc "The module that gives a person what they wrote as a visitor, for `resources`."
  def claim(resources) do
    body =
      if resources == [] do
        "  def claim(_visitor_id, _user), do: :ok\n"
      else
        """
          require Ash.Query

          @resources [#{Enum.map_join(resources, ", ", &"MyApp.Content.#{&1}")}]

          def claim(visitor_id, %{id: user_id}) when is_binary(visitor_id) do
            for resource <- @resources do
              resource
              |> Ash.Query.filter(visitor_id == ^visitor_id and is_nil(user_id))
              |> Ash.bulk_update!(:claim, %{user_id: user_id},
                strategy: [:atomic, :stream],
                authorize?: false,
                return_errors?: true
              )
            end

            :ok
          end

          def claim(_visitor_id, _user), do: :ok
        """
      end

    """
    defmodule MyApp.Accounts.Claim do
      @moduledoc "Gives a person who signs in the rows they wrote as a visitor (`design/FR-336`)."

    #{body}end
    """
  end

  def teams_alone do
    ~S'''
    defmodule MyApp.Accounts.Teams do
      @moduledoc "Organizations, which this application has none of: each person acts alone."

      def current(_user, _organization_id), do: nil

      def arrive(_user, _invitation, _new?), do: nil
    end
    '''
  end

  def who(organizations?) do
    ~S'''
    defmodule MyAppWeb.Who do
      @moduledoc """
      Who sent a request: the visitor, the person signed in, and the
      organization they act in and their role there (`design/FR-336`).
      """
    ALIAS
      defstruct visitor_id: nil, user: nil, organization_id: nil, role: nil

      def from_conn(%Plug.Conn{} = conn), do: conn |> Plug.Conn.get_session() |> from_session()

      def from_session(session) do
        case AshAuthentication.Plug.Helpers.authenticate_resource_from_session(
               MyApp.Accounts.User,
               session,
               :my_app,
               []
             ) do
          {:ok, user} -> %{for_user(user, session["organization_id"]) | visitor_id: session["visitor_id"]}
          :error -> %__MODULE__{visitor_id: session["visitor_id"]}
        end
      end

    FOR_USER
    end
    '''
    |> String.replace("ALIAS\n", who_alias(organizations?))
    |> String.replace("FOR_USER\n", who_for_user(organizations?))
  end

  defp who_alias(true), do: "\n  alias MyApp.Accounts.Teams\n\n"
  defp who_alias(false), do: "\n"

  defp who_for_user(true) do
    ~S'''
      def for_user(user, organization_id \\ nil) do
        case Teams.current(user, organization_id) do
          %{organization_id: organization, role: role} ->
            %__MODULE__{user: user, organization_id: organization, role: role}

          nil ->
            %__MODULE__{user: user}
        end
      end
    '''
  end

  defp who_for_user(false) do
    ~S'''
      def for_user(user, _organization_id \\ nil), do: %__MODULE__{user: user}
    '''
  end

  def client_address do
    ~S'''
    defmodule MyAppWeb.ClientAddress do
      @moduledoc """
      The address a request came from (`design/FR-336`): the connection's
      peer, or, when that peer is a trusted proxy, the last address of its
      `X-Forwarded-For`. Trusted proxies are
      `config :my_app, :trusted_proxies`, CIDR strings; unset, loopback and
      the private networks.
      """

      import Bitwise

      @private ~w(127.0.0.0/8 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 ::1/128 fc00::/7)

      def client(%Plug.Conn{remote_ip: peer} = conn) do
        with true <- Enum.any?(trusted(), &in_range?(peer, &1)),
             [_ | _] = forwarded <- forwarded(conn),
             {:ok, address} <- forwarded |> List.last() |> parse() do
          address
        else
          _peer_is_the_client -> peer
        end
      end

      defp in_range?(address, range) do
        {base, bits} =
          case String.split(range, "/", parts: 2) do
            [base, bits] -> {base, String.to_integer(bits)}
            [base] -> {base, nil}
          end

        with {:ok, base} <- parse(base),
             true <- tuple_size(base) == tuple_size(address) do
          width = tuple_size(address) * if(tuple_size(address) == 4, do: 8, else: 16)
          shift = width - (bits || width)
          bsr(to_integer(address), shift) == bsr(to_integer(base), shift)
        else
          _other -> false
        end
      end

      defp forwarded(conn) do
        conn
        |> Plug.Conn.get_req_header("x-forwarded-for")
        |> Enum.flat_map(&String.split(&1, ","))
        |> Enum.map(&String.trim/1)
        |> Enum.reject(&(&1 == ""))
      end

      defp parse(text), do: text |> String.to_charlist() |> :inet.parse_strict_address()

      defp to_integer({a, b, c, d}), do: (a <<< 24) + (b <<< 16) + (c <<< 8) + d

      defp to_integer(address) when tuple_size(address) == 8,
        do: address |> Tuple.to_list() |> Enum.reduce(0, &((&2 <<< 16) + &1))

      defp trusted, do: Application.get_env(:my_app, :trusted_proxies, @private)
    end
    '''
  end

  def auth_controller do
    ~S'''
    defmodule MyAppWeb.AuthController do
      use MyAppWeb, :controller

      alias AshAuthentication.{Info, Strategy}
      alias AshAuthentication.Plug.Helpers
      alias MyApp.Accounts.{Claim, Limiter, Teams, User}

      @mismatch "That email and password do not match."
      @failed "This could not be saved. Please try again."

      def new_account(conn, _params), do: render(conn, :sign_up, email: "", errors: [])

      def new_session(conn, _params), do: render(conn, :sign_in, email: "", errors: [])

      def sign_up(conn, params) do
        {email, password} = credentials(params)
        keys = keys(conn, email)

        with :ok <- Limiter.hit(keys),
             {:ok, user} <- Strategy.action(strategy(), :register, %{"email" => email, "password" => password}) do
          Limiter.refund(keys)
          signed_in(conn, user, true)
        else
          {:wait, seconds} ->
            render(conn, :sign_up, email: email, errors: [Limiter.message(seconds)])

          {:error, error} ->
            render(conn, :sign_up, email: email, errors: sentences(error))
        end
      end

      def sign_in(conn, params) do
        {email, password} = credentials(params)
        keys = keys(conn, email)

        with :ok <- Limiter.hit(keys),
             {:ok, user} <- Strategy.action(strategy(), :sign_in, %{"email" => email, "password" => password}) do
          Limiter.refund(keys)
          Limiter.forget({:email, normal(email)})
          signed_in(conn, user, false)
        else
          {:wait, seconds} ->
            render(conn, :sign_in, email: email, errors: [Limiter.message(seconds)])

          {:error, _error} ->
            render(conn, :sign_in, email: email, errors: [@mismatch])
        end
      end

      def sign_out(%{method: "POST"} = conn, _params) do
        if user = conn.assigns.who.user, do: disconnect(user)

        conn
        |> Helpers.revoke_session_tokens(:my_app)
        |> configure_session(drop: true)
        |> redirect(to: "/")
      end

      def sign_out(conn, _params) do
        if conn.assigns.who.user,
          do: render(conn, :sign_out),
          else: redirect(conn, to: "/")
      end

      @doc "Closes every open page `user` has, so each reconnects as who its session now says."
      def disconnect(user), do: MyAppWeb.Endpoint.broadcast(live_socket_id(user), "disconnect", %{})

      defp live_socket_id(user), do: "users_sessions:#{user.id}"

      defp signed_in(conn, user, new?) do
        :ok = Claim.claim(get_session(conn, :visitor_id), user)
        organization = Teams.arrive(user, get_session(conn, :invitation), new?)

        conn
        |> Helpers.store_in_session(user)
        |> put_session(:live_socket_id, live_socket_id(user))
        |> delete_session(:invitation)
        |> put_session(:organization_id, organization)
        |> redirect(to: "/")
      end

      defp strategy, do: Info.strategy!(User, :password)

      defp credentials(params),
        do: {String.trim(to_string(params["email"])), to_string(params["password"])}

      defp keys(conn, email),
        do: [{:email, normal(email)}, {:address, conn |> MyAppWeb.ClientAddress.client() |> :inet.ntoa() |> to_string()}]

      defp normal(email), do: String.downcase(email)

      defp sentences(%{errors: [_ | _] = errors}), do: errors |> Enum.map(&sentence/1) |> Enum.uniq()
      defp sentences(_error), do: [@failed]

      defp sentence(%{field: :email, message: message}) when is_binary(message) do
        if message =~ "taken",
          do: "An account with that email already exists. Sign in instead.",
          else: "Enter a valid email address."
      end

      defp sentence(%{field: :password}), do: "Choose a password of at least 8 characters."
      defp sentence(_error), do: @failed
    end
    '''
  end

  def auth_html do
    ~S'''
    defmodule MyAppWeb.AuthHTML do
      use MyAppWeb, :html

      attr :errors, :list, required: true

      def errors(assigns) do
        ~H"""
        <div data-generated="errors" :if={@errors != []} style="color:#b91c1c;margin:0 0 1rem">
          <p :for={message <- @errors}>{message}</p>
        </div>
        """
      end

      def sign_up(assigns) do
        ~H"""
        <main data-generated="auth" style="max-width:24rem;margin:3rem auto;padding:0 1rem">
          <h1>Create your account</h1>
          <.errors errors={@errors} />
          <form id="sign-up" method="post" action="/sign-up" style="display:grid;gap:.5rem">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <label for="sign-up-email">Email</label>
            <input id="sign-up-email" type="email" name="email" value={@email} autocomplete="email" />
            <label for="sign-up-password">Password</label>
            <input id="sign-up-password" type="password" name="password" autocomplete="new-password" />
            <button type="submit">Sign up</button>
          </form>
          <p>Already have an account? <a href="/sign-in">Sign in</a></p>
        </main>
        """
      end

      def sign_in(assigns) do
        ~H"""
        <main data-generated="auth" style="max-width:24rem;margin:3rem auto;padding:0 1rem">
          <h1>Sign in</h1>
          <.errors errors={@errors} />
          <form id="sign-in" method="post" action="/sign-in" style="display:grid;gap:.5rem">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <label for="sign-in-email">Email</label>
            <input id="sign-in-email" type="email" name="email" value={@email} autocomplete="email" />
            <label for="sign-in-password">Password</label>
            <input id="sign-in-password" type="password" name="password" autocomplete="current-password" />
            <button type="submit">Sign in</button>
          </form>
          <p>New here? <a href="/sign-up">Create an account</a></p>
        </main>
        """
      end

      def sign_out(assigns) do
        ~H"""
        <main data-generated="auth" style="max-width:24rem;margin:3rem auto;padding:0 1rem">
          <h1>Sign out</h1>
          <form id="sign-out" method="post" action="/sign-out">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <button type="submit">Sign out</button>
          </form>
        </main>
        """
      end
    end
    '''
  end

  def guide(:accounts) do
    """

    ## Accounts

    People sign up, in and out at `/sign-up`, `/sign-in` and `/sign-out`
    (`MyAppWeb.AuthController`). Who sent a request is `MyAppWeb.Who`: the
    router assigns it as `conn.assigns.who` and each LiveView as
    `socket.assigns.who`, with `who.user` set once someone is signed in. An
    entity scoped to an account carries a `user_id` and its policies read
    only the actor's rows: pass `actor: who.user` to every read and write,
    and never take a user id from a parameter or an event.
    """
  end

  def guide(:organizations) do
    """

    ## Organizations

    An entity scoped to an organization is multitenant on `organization_id`.
    Every read and write of it passes
    `actor: who.user, tenant: who.organization_id`; the policies check the
    actor belongs to that organization and that their role may run the
    operation (`MyApp.Accounts.Roles`). Never pass `authorize?: false`, read
    without a tenant, or query its table with Ecto. The probe signs in as a
    second organization and names any read that returns another
    organization's rows, but it cannot reach a custom page loader, so keep
    every loader on the same scoped reads. Members, invitations and roles
    live at `/organizations` and `/members`.
    """
  end

  def nav(organizations?) do
    links =
      if organizations?,
        do: ~s(\n  <a href="/organizations">Organizations</a>\n  <a href="/members">Members</a>),
        else: ""

    """
    <nav data-generated="account" :if={assigns[:who] && @who.user} style="display:flex;gap:1rem;justify-content:flex-end;padding:.5rem 1rem;font-size:.875rem">
      <span>{@who.user.email}</span>#{links}
      <form data-generated="sign-out" method="post" action="/sign-out" style="margin:0">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <button type="submit">Sign out</button>
      </form>
    </nav>
    <nav data-generated="sign-in" :if={!(assigns[:who] && @who.user)} style="display:flex;gap:1rem;justify-content:flex-end;padding:.5rem 1rem;font-size:.875rem">
      <a href="/sign-in">Sign in</a>
      <a href="/sign-up">Sign up</a>
    </nav>\
    """
  end

  def routes do
    """
      scope "/", MyAppWeb do
        pipe_through :browser

        get "/sign-up", AuthController, :new_account
        post "/sign-up", AuthController, :sign_up
        get "/sign-in", AuthController, :new_session
        post "/sign-in", AuthController, :sign_in
        post "/sign-out", AuthController, :sign_out
        get "/sign-out", AuthController, :sign_out
      end

    """
  end
end
