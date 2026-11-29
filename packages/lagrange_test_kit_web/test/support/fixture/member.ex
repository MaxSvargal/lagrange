defmodule Lagrange.TestKitWeb.Fixture.MemberHook do
  @moduledoc "The fixture product's members-only gate: a signed-in user bound to a tenant, else `/sign-in`; one whose password expired goes to `/account/password`."
  import Phoenix.Component, only: [assign: 3]

  alias Lagrange.Accounts.Binding

  def on_mount(:required, _params, session, socket) do
    with %{} = user <- socket.assigns[:current_user],
         {:ok, scope} <- Binding.from_session(session, user) do
      if session["password_expired"],
        do: {:halt, Phoenix.LiveView.redirect(socket, to: "/account/password")},
        else: {:cont, assign(socket, :scope, scope)}
    else
      _refused -> {:halt, Phoenix.LiveView.redirect(socket, to: "/sign-in")}
    end
  end
end

defmodule Lagrange.TestKitWeb.Fixture.MemberLive do
  @moduledoc "The fixture product's members-only page: who is signed in, and to which tenant."
  use Phoenix.LiveView

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_user
    tenant_id = Lagrange.Scope.tenant_id(socket.assigns.scope)

    tenant =
      Enum.find(Lagrange.Accounts.Binding.organizations(user), &(&1.tenant_id == tenant_id))

    {:ok, assign(socket, :tenant, tenant.name)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <section data-part="member">
      <p data-part="email">{@current_user.email}</p>
      <p data-part="tenant">{@tenant}</p>
    </section>
    """
  end
end

defmodule Lagrange.TestKitWeb.Fixture.SessionsLive do
  @moduledoc "The fixture product's sessions page: the member's current session, which can be named, and one other, which can be ended."
  use Phoenix.LiveView

  @impl true
  def mount(_params, _session, socket) do
    sessions = [
      %{id: "current", name: "This browser", current?: true},
      %{id: "other", name: "A phone", current?: false}
    ]

    {:ok, assign(socket, :sessions, sessions)}
  end

  @impl true
  def handle_event("end_session", %{"id" => id}, socket) do
    {:noreply, update(socket, :sessions, &Enum.reject(&1, fn session -> session.id == id end))}
  end

  def handle_event("name_session", %{"name" => name}, socket) do
    {:noreply,
     update(socket, :sessions, fn [current | others] -> [%{current | name: name} | others] end)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <section data-part="sessions">
      <p>{length(@sessions)} {if length(@sessions) == 1, do: "session", else: "sessions"}</p>
      <div :for={session <- @sessions} data-part="session">
        <p>{session.name}</p>
        <span :if={session.current?}>Current session</span>
        <button :if={not session.current?} phx-click="end_session" phx-value-id={session.id}>
          End session
        </button>
      </div>
      <form id="name-session" phx-submit="name_session">
        <input name="name" value="" />
        <button>Name this session</button>
      </form>
    </section>
    """
  end
end

defmodule Lagrange.TestKitWeb.Fixture.Members do
  @moduledoc "The fixture product's one sign-in option: a conn signed in as a role, in a tenant of its own."

  alias Lagrange.Platform.TestSupport.Generators.Accounts
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  def sign_in_as(conn, role) do
    send(self(), {:signed_in, role})
    tenant = Tenancy.active_tenant()
    {member, _password} = Accounts.confirmed_user()
    Accounts.membership(member, tenant)

    {Lagrange.TestKit.SignIn.sign_in(conn, member, sign_in: :platform), tenant.id}
  end

  def sign_in_expired(conn, role) do
    {conn, tenant} = sign_in_as(conn, role)
    {Plug.Conn.put_session(conn, "password_expired", true), tenant}
  end
end
