defmodule Lagrange.TestKitWeb.Fixture.NotesLive do
  @moduledoc "The fixture product's page: its notes, newest last."
  use Phoenix.LiveView

  @impl true
  def mount(_params, _session, socket),
    do: {:ok, assign(socket, :notes, Ash.read!(Lagrange.TestKitWeb.Fixture.Note))}

  @impl true
  def render(assigns) do
    ~H"""
    <section data-part="notes">
      <p :for={note <- @notes} data-part="note">{note.title}</p>
    </section>
    """
  end
end

defmodule Lagrange.TestKitWeb.Fixture.NoteNotFound do
  @moduledoc "No note of the signed-in tenant has the id."
  defexception message: "no such note", plug_status: 404
end

defmodule Lagrange.TestKitWeb.Fixture.NoteLive do
  @moduledoc "The fixture product's note page: one note of the signed-in tenant."
  use Phoenix.LiveView

  alias Lagrange.TestKitWeb.Fixture.Note
  alias Lagrange.TestKitWeb.Fixture.NoteNotFound

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    tenant = Lagrange.Scope.tenant_id(socket.assigns.scope)

    case Ash.get(Note, id, tenant: tenant, not_found_error?: false) do
      {:ok, %Note{} = note} -> {:ok, assign(socket, :note, note)}
      {:ok, nil} -> raise NoteNotFound
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <p data-part="note">{@note.title}</p>
    """
  end
end

defmodule Lagrange.TestKitWeb.Fixture.Gate do
  @moduledoc "The fixture product's gate renderer: the ask's label and one button per action."
  use Phoenix.Component

  @doc "Draws `ask` as the surface and journey kits read it."
  attr :ask, :map, required: true
  attr :params, :map, default: %{}
  attr :error, :any, default: nil
  attr :target, :any, default: nil

  def gate(assigns) do
    ~H"""
    <form
      id={"gate-#{@ask.gate_id}-form"}
      data-part="gate"
      data-as={@ask.as || :inline}
      phx-submit="decide"
      phx-target={@target}
    >
      <p>{@ask.label}</p>
      <button
        :for={action <- @ask.actions}
        type="submit"
        name="action"
        value={action.name}
        data-part="gate-action"
        data-action={action.name}
      >
        {action.label}
      </button>
    </form>
    """
  end
end

defmodule Lagrange.TestKitWeb.Fixture.GatePane do
  @moduledoc "The fixture product's gate pane: the open gate's ask, decided on submit."
  use Phoenix.LiveComponent

  alias Lagrange.Engine.Gates

  @impl true
  def update(assigns, socket) do
    socket = assign(socket, assigns)
    {:ok, ask} = Gates.ask(socket.assigns.gate_id, scope: socket.assigns.scope)
    {:ok, assign(socket, :ask, ask)}
  end

  @impl true
  def handle_event("decide", %{"action" => action} = params, socket) do
    inputs = Map.drop(params, ["action", "gate_id"])
    gate_id = socket.assigns.gate_id
    {:ok, _run} = Gates.decide(gate_id, action, inputs, scope: socket.assigns.scope)
    send(self(), {:gate_decided, gate_id})
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div><Lagrange.TestKitWeb.Fixture.Gate.gate ask={@ask} target={@myself} /></div>
    """
  end
end

defmodule Lagrange.TestKitWeb.Fixture.Router do
  @moduledoc "The fixture product's routes."
  use Phoenix.Router
  import Phoenix.LiveView.Router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
  end

  scope "/" do
    pipe_through :browser
    live "/notes", Lagrange.TestKitWeb.Fixture.NotesLive, :index
  end

  live_session :members,
    on_mount: [
      {AshAuthentication.Phoenix.LiveSession, {:set_otp_app, :lagrange_kernel}},
      {AshAuthentication.Phoenix.LiveSession, :default},
      {Lagrange.TestKitWeb.Fixture.MemberHook, :required}
    ] do
    scope "/" do
      pipe_through :browser
      live "/members/me", Lagrange.TestKitWeb.Fixture.MemberLive, :show
      live "/members/sessions", Lagrange.TestKitWeb.Fixture.SessionsLive, :index
      live "/notes/:id", Lagrange.TestKitWeb.Fixture.NoteLive, :show
      live "/settings/open", Lagrange.TestKitWeb.Fixture.SettingsLive, :open
    end
  end

  live_session :settings,
    on_mount: [
      {AshAuthentication.Phoenix.LiveSession, {:set_otp_app, :lagrange_kernel}},
      {AshAuthentication.Phoenix.LiveSession, :default},
      {Lagrange.TestKitWeb.Fixture.MemberHook, :required},
      {Lagrange.TestKitWeb.Fixture.RoleHook, :administrator}
    ] do
    scope "/" do
      pipe_through :browser
      live "/settings/users", Lagrange.TestKitWeb.Fixture.SettingsLive, :users
    end
  end

  live_session :settings_detour,
    on_mount: [
      {AshAuthentication.Phoenix.LiveSession, {:set_otp_app, :lagrange_kernel}},
      {AshAuthentication.Phoenix.LiveSession, :default},
      {Lagrange.TestKitWeb.Fixture.MemberHook, :required},
      {Lagrange.TestKitWeb.Fixture.RoleHook, :detour}
    ] do
    scope "/" do
      pipe_through :browser
      live "/settings/billing", Lagrange.TestKitWeb.Fixture.SettingsLive, :billing
    end
  end

  live_session :test_only do
    scope "/test" do
      pipe_through :browser
      live "/notes", Lagrange.TestKitWeb.Fixture.NotesLive, :index
      live "/notes/all", Lagrange.TestKitWeb.Fixture.NotesLive, :index
      live "/screen/sound", Lagrange.TestKitWeb.Fixture.ScreenLive, :sound
      live "/screen/shown", Lagrange.TestKitWeb.Fixture.ScreenLive, :shown
      live "/screen/forged", Lagrange.TestKitWeb.Fixture.ScreenLive, :forged
      live "/screen/swapped", Lagrange.TestKitWeb.Fixture.ScreenLive, :swapped
      live "/screen/task", Lagrange.TestKitWeb.Fixture.ScreenLive, :task
    end
  end
end

defmodule Lagrange.TestKitWeb.Fixture.Endpoint do
  @moduledoc "The fixture product's endpoint."
  use Phoenix.Endpoint, otp_app: :lagrange_test_kit_web

  @session [store: :cookie, key: "_fixture", signing_salt: "fixture-session"]

  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session]]

  plug Plug.Session, @session
  plug Lagrange.TestKitWeb.Fixture.Router
end

defmodule Lagrange.TestKitWeb.Fixture.Gettext do
  @moduledoc "The fixture product's Gettext backend."
  use Gettext.Backend, otp_app: :lagrange_test_kit_web
end

defmodule Lagrange.TestKitWeb.Fixture.ConnCase do
  @moduledoc "The case a fixture suite runs in: the platform's sandbox, the engine's fakes, a connection."
  use ExUnit.CaseTemplate

  using do
    quote do
      @endpoint Lagrange.TestKitWeb.Fixture.Endpoint
      import Plug.Conn
      import Phoenix.ConnTest
    end
  end

  setup tags do
    Lagrange.Engine.Test.PlatformGlue.sandbox(tags)
    :ok = Lagrange.Engine.Test.DataCase.bind_ports(tags)
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end
end
