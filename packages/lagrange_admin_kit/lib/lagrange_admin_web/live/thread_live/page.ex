defmodule LagrangeAdminWeb.ThreadLive.Page do
  @moduledoc """
  `/threads/:id`: one conversation, read-only: its runs, newest first, and
  its messages in order with each one's fate, the latest page first and the
  earlier ones a click away (`admin-console/FR-053`). Opening it records
  the operator's read of the thread's tenant, once an hour.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  require Ash.Query

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Message
  alias Lagrange.Engine.TerminalCause
  alias Lagrange.Engine.Thread
  alias Lagrange.Operators.Audit
  alias LagrangeAdminWeb.Format
  alias LagrangeAdminWeb.Links
  alias LagrangeAdminWeb.ThreadLive

  @messages 100

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    operator = socket.assigns.current_user

    case Ash.get(Thread, id, actor: operator) do
      {:ok, thread} ->
        if connected?(socket),
          do: Audit.record_read(operator, "/threads/#{thread.id}", thread.tenant_id)

        {:ok,
         assign(socket,
           page_title: thread.title || "Thread",
           live_resource: ThreadLive,
           thread: thread,
           runs: read(runs(thread), operator),
           messages: [],
           earlier?: false
         )
         |> earlier_messages()}

      {:error, _not_found} ->
        {:ok,
         socket
         |> put_flash(:error, "That thread does not exist.")
         |> push_navigate(to: ~p"/threads")}
    end
  end

  defp runs(thread) do
    Run
    |> Ash.Query.filter(thread_id == ^thread.id)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.load(:kind)
  end

  # One page of messages before the oldest one shown, read newest first. One
  # row past the page says whether more remain, so a chat of exactly one page
  # offers nothing earlier. `id` breaks ties between messages written at one
  # instant, so a page edge repeats none and skips none.
  defp earlier_messages(socket) do
    %{thread: thread, messages: shown, current_user: operator} = socket.assigns

    rows =
      thread
      |> messages_before(List.first(shown))
      |> Ash.Query.limit(@messages + 1)
      |> read(operator)

    socket
    |> assign(:earlier?, length(rows) > @messages)
    |> assign(:messages, rows |> Enum.take(@messages) |> Enum.reverse() |> Kernel.++(shown))
  end

  defp messages_before(thread, nil), do: messages(thread)

  defp messages_before(thread, %{inserted_at: at, id: id}) do
    thread
    |> messages()
    |> Ash.Query.filter(inserted_at < ^at or (inserted_at == ^at and id < ^id))
  end

  defp messages(thread) do
    Message
    |> Ash.Query.filter(thread_id == ^thread.id)
    |> Ash.Query.sort(inserted_at: :desc, id: :desc)
  end

  defp read(query, operator) do
    case Ash.read(query, actor: operator) do
      {:ok, rows} -> rows
      {:error, _error} -> []
    end
  end

  @impl true
  def handle_event("earlier-messages", _params, %{assigns: %{earlier?: false}} = socket),
    do: {:noreply, socket}

  def handle_event("earlier-messages", _params, socket),
    do: {:noreply, earlier_messages(socket)}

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
      step_up={assigns[:step_up]}
    >
      <div id="thread" class="space-y-6">
        <.link navigate={~p"/threads"} class="link link-hover text-sm text-base-content/70">
          <.icon name="hero-arrow-left" class="size-4" /> Threads
        </.link>

        <.page_header title={@thread.title || "Untitled thread"} class="space-y-1">
          <div class="flex flex-wrap items-center gap-2 text-sm text-base-content/70">
            <span>Tenant: <Links.tenant item={@thread} /></span>
            <span>Project: {@thread.project_id}</span>
            <span>Started {Format.datetime(@thread.inserted_at)}</span>
            <span :if={@thread.deleted_at} class="badge badge-warning">
              Deleted {Format.datetime(@thread.deleted_at)}
            </span>
          </div>
        </.page_header>

        <.card title="Runs">
          <p :if={@runs == []} class="text-base-content/60">No runs.</p>
          <.table
            :if={@runs != []}
            id="runs"
            rows={@runs}
            class="table table-sm"
            row_attrs={fn run -> %{"id" => "run-#{run.id}"} end}
          >
            <:col :let={run} label="Run">
              <.link navigate={~p"/runs/#{run.id}"} class="link">
                {Links.short(run.id)}
              </.link>
            </:col>
            <:col :let={run} label="Kind">{run.kind}</:col>
            <:col :let={run} label="State">{run.state}</:col>
            <:col :let={run} label="Cause">
              {run.terminal_cause && TerminalCause.label(run.terminal_cause)}
            </:col>
            <:col :let={run} label="Created">{Format.datetime(run.inserted_at)}</:col>
            <:col :let={run} label="Ended">{Format.datetime(run.terminated_at) || "—"}</:col>
          </.table>
        </.card>

        <.card title="Messages">
          <p :if={@earlier?} class="text-sm text-base-content/60">
            Showing the latest {length(@messages)}.
          </p>
          <div :if={@earlier?} class="card-actions">
            <button
              id="earlier-messages"
              type="button"
              class="btn btn-ghost btn-sm"
              phx-click="earlier-messages"
            >
              Show earlier messages
            </button>
          </div>
          <p :if={@messages == []} class="text-base-content/60">No messages.</p>
          <ol id="messages" class="space-y-3">
            <li :for={message <- @messages} id={"message-#{message.id}"} class="space-y-1">
              <div class="flex flex-wrap gap-2 text-xs text-base-content/60">
                <span>{Format.datetime(message.inserted_at)}</span>
                <span>to {message.role || message.addressee_kind}</span>
                <span class={["badge badge-xs", message.fate == :undelivered && "badge-error"]}>
                  {message.fate}
                </span>
              </div>
              <p class="whitespace-pre-wrap text-sm">{message.body}</p>
            </li>
          </ol>
        </.card>
      </div>
    </Layouts.admin>
    """
  end
end
