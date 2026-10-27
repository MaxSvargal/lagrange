defmodule LagrangeAdminWeb.PromptLive.Index do
  @moduledoc """
  `/agents/prompts`: every prompt subject, its newest published version and
  a link to its page (`admin-console/FR-041`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias Lagrange.Engine.Prompt.Subject
  alias LagrangeAdminWeb.Format

  @impl true
  def mount(_params, _session, socket) do
    current =
      case Lagrange.Engine.current_prompt_versions(actor: socket.assigns.current_user) do
        {:ok, rows} -> Map.new(rows, &{&1.subject, &1})
        {:error, _error} -> %{}
      end

    {:ok, assign(socket, page_title: "Prompts", subjects: Subject.all(), current: current)}
  end

  @doc "The prompt subject an agent subject's prompt is published for, or `nil`."
  @spec for_agent(String.t()) :: String.t() | nil
  def for_agent(subject) do
    prompts = Subject.all()

    subject
    |> Lagrange.Engine.Profiles.Subjects.chain()
    |> Enum.reverse()
    |> Enum.find(&(&1 in prompts))
  rescue
    _not_a_subject -> nil
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin
      socket={@socket}
      flash={@flash}
      fluid?={false}
      live_resource={nil}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
    >
      <div id="prompts" class="space-y-4">
        <.link navigate={~p"/agents"} class="link link-hover text-sm text-base-content/70">
          <.icon name="hero-arrow-left" class="size-4" /> Agents
        </.link>
        <h1 class="text-2xl font-semibold">Prompts</h1>
        <p class="text-sm text-base-content/70">
          Every prompt the agents run. A published version runs only where a profile layer names it.
        </p>
        <.table
          id="prompt-index-rows"
          table_id="prompt-index"
          rows={@subjects}
          class="table table-sm"
          row_attrs={fn subject -> %{"data-subject" => subject} end}
        >
          <:col :let={subject} label="Subject">
            <.link navigate={~p"/agents/prompts/#{subject}"} class="link">{subject}</.link>
          </:col>
          <:col :let={subject} label="Newest version">
            <span :if={@current[subject]}>v{@current[subject].version}</span>
            <span :if={!@current[subject]} class="text-base-content/60">shipped only</span>
          </:col>
          <:col :let={subject} label="Published">
            {@current[subject] && Format.datetime(@current[subject].inserted_at)}
          </:col>
        </.table>
      </div>
    </Layouts.admin>
    """
  end
end
