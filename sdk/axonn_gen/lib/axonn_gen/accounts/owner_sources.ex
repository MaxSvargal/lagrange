defmodule AxonnGen.Accounts.OwnerSources do
  @moduledoc """
  The owner's accounts page, where the owner sets a person's password
  (`design/FR-336`): the sources, written for the app `my_app`.
  """

  def passwords do
    ~S'''
    defmodule MyApp.Accounts.Passwords do
      @moduledoc "The owner's view of accounts: each person, and a new password that ends their sessions (`design/FR-336`)."

      @owner [context: %{owner_area: true}]

      def accounts, do: MyApp.Accounts.User |> Ash.Query.sort(:email) |> Ash.read!(@owner)

      def set(id, password) do
        MyApp.Repo.transaction(fn ->
          with {:ok, user} <- Ash.get(MyApp.Accounts.User, id, @owner),
               {:ok, user} <-
                 user
                 |> Ash.Changeset.for_update(:set_password, %{password: password}, @owner)
                 |> Ash.update(),
               :ok <- revoke(user) do
            user
          else
            {:error, error} -> MyApp.Repo.rollback(error)
          end
        end)
      end

      defp revoke(user) do
        MyApp.Accounts.Token
        |> Ash.bulk_update(:revoke_all_stored_for_subject, %{subject: AshAuthentication.user_to_subject(user)},
          strategy: [:atomic, :atomic_batches, :stream],
          authorize?: false,
          return_errors?: true
        )
        |> case do
          %{status: :success} -> :ok
          %{errors: errors} -> {:error, errors}
        end
      end
    end
    '''
  end

  def notices do
    ~S'''
    defmodule MyApp.Accounts.Notices do
      @moduledoc "Mail a person is sent about their account, when the application has a mailer (`design/FR-336`)."

      @mailer MyApp.Mailer

      @doc "Tells `user` the owner set their password: `:sent`, or `:not_sent` without a mailer."
      def password_set(user) do
        if Code.ensure_loaded?(@mailer) and Code.ensure_loaded?(Swoosh.Email) do
          email =
            apply(Swoosh.Email, :new, [
              [
                to: to_string(user.email),
                from: Application.get_env(:my_app, :mail_from, "no-reply@localhost"),
                subject: "Your password was changed",
                text_body: "The owner set a new password for your account. Ask them for it, then sign in."
              ]
            ])

          case apply(@mailer, :deliver, [email]) do
            {:ok, _receipt} -> :sent
            {:error, _reason} -> :not_sent
          end
        else
          :not_sent
        end
      end
    end
    '''
  end

  def controller do
    ~S'''
    defmodule MyAppWeb.OwnerAccountsController do
      @moduledoc "The owner's list of accounts, where they set a person's password (`design/FR-336`)."

      use MyAppWeb, :controller

      alias MyApp.Accounts.{Notices, Passwords}

      def index(conn, _params), do: page(conn, nil, nil, [])

      def password(conn, %{"id" => id} = params) do
        case Passwords.set(id, to_string(params["password"])) do
          {:ok, user} ->
            MyAppWeb.AuthController.disconnect(user)
            page(conn, notice(user, Notices.password_set(user)), nil, [])

          {:error, error} ->
            if password?(error),
              do: conn |> put_status(:unprocessable_entity) |> page(nil, id, ["Choose a password of at least 8 characters."]),
              else: conn |> put_status(:not_found) |> page("That account no longer exists.", nil, [])
        end
      end

      defp password?(%{errors: errors}) when is_list(errors), do: Enum.any?(errors, &(Map.get(&1, :field) == :password))
      defp password?(_error), do: false

      defp page(conn, notice, failed, errors),
        do: render(conn, :index, users: Passwords.accounts(), notice: notice, failed: failed, errors: errors)

      defp notice(user, :sent), do: "Password set for #{user.email}, who was told by mail."

      defp notice(user, :not_sent),
        do: "Password set for #{user.email}. No mail is set up, so pass the new password on to them yourself."
    end
    '''
  end

  def html do
    ~S'''
    defmodule MyAppWeb.OwnerAccountsHTML do
      use MyAppWeb, :html

      def index(assigns) do
        ~H"""
        <main data-generated="owner-accounts" style="max-width:56rem;margin:2rem auto;padding:0 1rem">
          <h1>Accounts</h1>
          <p :if={@notice} data-generated="notice">{@notice}</p>
          <p :if={@users == []}>Nobody has signed up yet.</p>
          <table :if={@users != []}>
            <thead>
              <tr><th>Email</th><th>New password</th></tr>
            </thead>
            <tbody>
              <tr :for={user <- @users} id={"account-#{user.id}"}>
                <td>{user.email}</td>
                <td>
                  <div :if={@failed == user.id} data-generated="errors" style="color:#b91c1c">
                    <p :for={message <- @errors}>{message}</p>
                  </div>
                  <form method="post" action={"/owner/accounts/#{user.id}/password"} style="display:flex;gap:.5rem">
                    <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                    <label for={"password-#{user.id}"}>New password</label>
                    <input id={"password-#{user.id}"} type="password" name="password" autocomplete="new-password" />
                    <button type="submit">Set password</button>
                  </form>
                </td>
              </tr>
            </tbody>
          </table>
        </main>
        """
      end
    end
    '''
  end

  def test do
    ~S'''
    defmodule MyAppWeb.OwnerAccountsTest do
      use ExUnit.Case, async: false

      import Phoenix.ConnTest
      import PhoenixTest
      import Plug.Conn, only: [put_req_header: 3]

      require Ash.Query

      @endpoint MyAppWeb.Endpoint

      setup do
        owner = Ecto.Adapters.SQL.Sandbox.start_owner!(MyApp.Repo, shared: true)
        on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
        MyApp.Accounts.Limiter.clear()
        :ok
      end

      test "a visitor is asked for the password before the accounts" do
        assert build_conn() |> get("/owner/accounts") |> response(401)
        assert build_conn() |> post("/owner/accounts/#{Ash.UUID.generate()}/password", %{}) |> response(401)
      end

      test "the owner sets a password: the person's session ends and the new password signs in" do
        email = "person-#{System.unique_integer([:positive])}@example.com"
        person = sign_up(email, "first-password") |> visit("/") |> assert_has("nav[data-generated=account]")
        user = user!(email)
        Phoenix.PubSub.subscribe(MyApp.PubSub, "users_sessions:#{user.id}")

        owner()
        |> visit("/owner/accounts")
        |> within("#account-#{user.id}", fn row ->
          row |> fill_in("New password", with: "second-password") |> click_button("Set password")
        end)
        |> assert_has("[data-generated=notice]", text: "pass the new password on to them yourself")

        assert_receive %Phoenix.Socket.Broadcast{event: "disconnect"}
        person |> visit("/") |> assert_has("nav[data-generated=sign-in]")
        sign_in(email, "first-password") |> assert_has("[data-generated=errors]")
        sign_in(email, "second-password") |> visit("/") |> assert_has("nav[data-generated=account]")
      end

      test "a short password is refused on the page, and the old one still signs in" do
        email = "person-#{System.unique_integer([:positive])}@example.com"
        sign_up(email, "first-password")
        user = user!(email)

        owner()
        |> visit("/owner/accounts")
        |> within("#account-#{user.id}", fn row ->
          row |> fill_in("New password", with: "short") |> click_button("Set password")
        end)
        |> assert_has("#account-#{user.id} [data-generated=errors]", text: "at least 8 characters")

        sign_in(email, "first-password") |> visit("/") |> assert_has("nav[data-generated=account]")
      end

      defp user!(email) do
        MyApp.Accounts.User
        |> Ash.Query.filter(email == ^email)
        |> Ash.read_one!(context: %{owner_area: true})
      end

      defp owner do
        put_req_header(build_conn(), "authorization", Plug.BasicAuth.encode_basic_auth("owner", Application.fetch_env!(:my_app, :owner_password)))
      end

      defp sign_up(email, password), do: submit_as(email, password, "/sign-up", "Sign up")

      defp sign_in(email, password), do: submit_as(email, password, "/sign-in", "Sign in")

      defp submit_as(email, password, path, button) do
        build_conn()
        |> visit(path)
        |> fill_in("Email", with: email)
        |> fill_in("Password", with: password)
        |> click_button(button)
      end
    end
    '''
  end

  @doc "The page's link on the owner area's index."
  def link, do: ~s(    <li><a href="/owner/accounts">Accounts</a></li>\n)

  @doc "The page's routes, inside the owner scope."
  def routes do
    ~s(    get "/accounts", OwnerAccountsController, :index\n) <>
      ~s(    post "/accounts/:id/password", OwnerAccountsController, :password\n)
  end
end
