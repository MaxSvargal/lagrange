defmodule Lagrange.TestKitWeb.Fixture.Screens do
  @moduledoc "The fixture product's screen notes (`verification/FR-1237`)."
  use Ash.Domain, otp_app: :lagrange_test_kit_web, validate_config_inclusion?: false

  resources do
    resource Lagrange.TestKitWeb.Fixture.ScreenNote
  end
end

defmodule Lagrange.TestKitWeb.Fixture.ScreenNote do
  @moduledoc "A note an owner archives or deletes, held in a shared ETS table."
  use Ash.Resource,
    domain: Lagrange.TestKitWeb.Fixture.Screens,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  attributes do
    uuid_primary_key :id
    attribute :tenant_id, :uuid, allow_nil?: false, public?: true
    attribute :title, :string, allow_nil?: false, public?: true
    attribute :archived?, :boolean, allow_nil?: false, default: false, public?: true
  end

  actions do
    defaults [:read, :destroy, create: [:tenant_id, :title]]

    update :archive do
      change set_attribute(:archived?, true)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if expr(tenant_id == ^actor(:tenant_id))
    end

    policy action_type([:update, :destroy]) do
      authorize_if expr(tenant_id == ^actor(:tenant_id) and ^actor(:role) == :owner)
    end

    policy action_type(:create) do
      authorize_if always()
    end
  end
end

defmodule Lagrange.TestKitWeb.Fixture.ScreenScope do
  @moduledoc "The screen fixture's scope: its actor only, for a resource with no tenant strategy."
  defstruct [:actor]

  defimpl Ash.Scope.ToOpts do
    def get_actor(%{actor: actor}), do: {:ok, actor}
    def get_tenant(_scope), do: :error
    def get_context(_scope), do: :error
    def get_tracer(_scope), do: :error
    def get_authorize?(_scope), do: :error
  end
end

defmodule Lagrange.TestKitWeb.Fixture.ScreenProduct do
  @moduledoc "The screen fixture's product: tenants and actors as plain maps, kinds `:owner` and `:viewer`."
  @behaviour Lagrange.Examples.Product

  @impl true
  def tenant(_opts), do: %{id: Ash.UUID.generate()}

  @impl true
  def actor(kind, tenant) when kind in [:owner, :viewer],
    do: %{id: Ash.UUID.generate(), role: kind, tenant_id: tenant.id}

  @impl true
  def tenant_state(tenant, :active), do: tenant

  @impl true
  def actor_kinds, do: [:owner, :viewer]

  @impl true
  def tenant_states, do: [:active]

  @impl true
  def member, do: :owner

  @impl true
  def scope(_tenant, actor), do: %Lagrange.TestKitWeb.Fixture.ScreenScope{actor: actor}

  @doc "One note in the tenant."
  def seed(tenant),
    do:
      Ash.Seed.seed!(Lagrange.TestKitWeb.Fixture.ScreenNote, %{
        tenant_id: tenant.id,
        title: "Minutes"
      })

  @doc "Signs the actor in by session, as the screens read it."
  def sign_in(conn, actor, tenant) do
    Plug.Test.init_test_session(conn, %{
      "actor" => %{"id" => actor.id, "role" => Atom.to_string(actor.role)},
      "tenant_id" => tenant.id
    })
  end

  @doc "A control's action: `data-action` on the note `phx-value-id`."
  def control(%{"data-action" => action, "phx-value-id" => id}),
    do: {Lagrange.TestKitWeb.Fixture.ScreenNote, String.to_existing_atom(action), id}

  def control(_attributes), do: nil
end

defmodule Lagrange.TestKitWeb.Fixture.ScreenLive do
  @moduledoc """
  The fixture product's notes screen, in five variants by live action:
  `:sound` draws `archive` only when allowed and refuses a forged event;
  `:shown` draws it for everyone; `:forged` runs it with `authorize?: false`;
  `:swapped` destroys the note when `archive` is pressed; `:task` is `:sound`
  with the action run in a task the screen starts.
  """
  use Phoenix.LiveView

  alias Lagrange.TestKitWeb.Fixture.ScreenNote

  @impl true
  def mount(_params, %{"actor" => actor, "tenant_id" => tenant_id}, socket) do
    actor = %{id: actor["id"], role: String.to_existing_atom(actor["role"]), tenant_id: tenant_id}
    {:ok, socket |> assign(actor: actor, refusal: nil) |> load()}
  end

  def mount(_params, _session, socket) do
    {:ok, assign(socket, actor: nil, refusal: nil, notes: [], allowed: MapSet.new())}
  end

  defp load(socket) do
    notes = Ash.read!(ScreenNote, actor: socket.assigns.actor)

    allowed =
      for note <- notes,
          Ash.can?({note, :archive}, socket.assigns.actor, maybe_is: false),
          into: MapSet.new(),
          do: note.id

    assign(socket, notes: notes, allowed: allowed)
  end

  @impl true
  def handle_event("archive", %{"id" => id}, socket) do
    note = Ash.get!(ScreenNote, id, authorize?: false)
    actor = socket.assigns.actor

    result =
      case socket.assigns.live_action do
        :forged -> Ash.update(note, %{}, action: :archive, authorize?: false)
        :swapped -> Ash.destroy(note, actor: actor)
        :task -> Task.await(Task.async(fn -> archive(note, actor) end))
        _checked -> archive(note, actor)
      end

    case result do
      {:error, %Ash.Error.Forbidden{}} ->
        {:noreply, assign(socket, :refusal, "You are not allowed to archive this note.")}

      _done ->
        {:noreply, load(socket)}
    end
  end

  defp archive(note, actor), do: Ash.update(note, %{}, action: :archive, actor: actor)

  @impl true
  def render(assigns) do
    ~H"""
    <section data-part="screen">
      <p :if={@refusal} data-part="refusal">{@refusal}</p>
      <div :for={note <- @notes} data-part="note">
        <p>{note.title}</p>
        <button
          :if={@live_action in [:shown, :swapped] or MapSet.member?(@allowed, note.id)}
          data-action="archive"
          phx-click="archive"
          phx-value-id={note.id}
        >
          Archive
        </button>
        <button
          :if={@live_action in [:sound, :forged, :task] and not MapSet.member?(@allowed, note.id)}
          data-action="archive"
          phx-value-id={note.id}
          disabled
          title="Only an owner archives a note"
        >
          Archive
        </button>
      </div>
    </section>
    """
  end
end
