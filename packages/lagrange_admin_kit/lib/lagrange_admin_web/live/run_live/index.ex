defmodule LagrangeAdminWeb.RunLive.Index do
  @moduledoc """
  `/runs`: the runs that share something, read-only, newest first.

    * `?digest=<d>` -- the runs with a stage that ran under manifest digest
      `d` (`admin-console/FR-032`: a stage's digest links here);
    * `?wall=<code>&role=<role>&period=<24h|7d|30d>` -- the runs with a
      stage of `role`, started in the period, that hit wall `code`
      (`admin-console/FR-033`: a wall count on the performance page links
      here);
    * `?wall_kind=invariant` -- the walls of kind `:invariant`
      (`agents/FR-265`), newest first, each naming its run.

  Each run links to its page. With no filter the page lists the latest runs.
  The filter is in the URL, so a list can be shared.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  require Ash.Query
  import Ash.Expr, only: [expr: 1, ref: 1]

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Role
  alias Lagrange.Engine.RunWall
  alias Lagrange.Engine.TerminalCause
  alias Lagrange.Engine.Walls
  alias LagrangeAdminWeb.Format
  alias LagrangeAdminWeb.Links

  @limit 100
  @periods %{"24h" => 1, "7d" => 7, "30d" => 30}

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "Runs", live_resource: nil)}
  end

  @impl true
  def handle_params(%{"wall_kind" => "invariant"}, _uri, socket) do
    walls =
      RunWall
      |> Ash.Query.filter(kind == :invariant)
      |> Ash.Query.sort(detected_at: :desc)
      |> Ash.Query.limit(@limit)
      |> Ash.read(actor: socket.assigns.current_user)
      |> case do
        {:ok, walls} -> walls
        {:error, _error} -> []
      end

    {:noreply, assign(socket, filter: {:wall_kind, :invariant}, runs: [], walls: walls)}
  end

  def handle_params(params, _uri, socket) do
    filter = filter(params)
    operator = socket.assigns.current_user

    runs =
      Run
      |> narrow(filter)
      |> of_pipeline(params)
      |> Ash.Query.sort(inserted_at: :desc)
      |> Ash.Query.limit(@limit)
      |> Ash.read(actor: operator)
      |> case do
        {:ok, runs} -> runs
        {:error, _error} -> []
      end

    {:noreply, assign(socket, filter: filter, runs: runs, walls: [])}
  end

  # `agents/FR-396`: a registered pipeline's name narrows the list to its runs.
  defp of_pipeline(query, %{"pipeline" => name}) when is_binary(name) do
    case Enum.find(Lagrange.Engine.Pipelines.names(), &(Atom.to_string(&1) == name)) do
      nil -> query
      pipeline -> Ash.Query.filter(query, pipeline == ^pipeline)
    end
  end

  defp of_pipeline(query, _params), do: query

  # Only a known code, role and period narrow the list; anything else in the
  # URL is ignored rather than refused.
  defp filter(%{"wall" => _wall} = params), do: wall_filter(params)

  defp filter(%{"digest" => digest}) when is_binary(digest) and digest != "",
    do: {:digest, digest}

  defp filter(_params), do: :none

  defp wall_filter(%{"wall" => wall} = params) do
    code = Enum.find(Map.keys(Walls.codes()), &(to_string(&1) == wall))
    role = Enum.find(Role.values(), &(to_string(&1) == params["role"]))
    days = Map.get(@periods, params["period"], 7)
    to = DateTime.utc_now()

    if code do
      {:wall,
       %{
         code: code,
         role: role,
         digest: non_empty(params["digest"]),
         from: DateTime.add(to, -days, :day),
         to: to,
         period: params["period"] || "7d"
       }}
    else
      :none
    end
  end

  defp non_empty(value) when is_binary(value) and value != "", do: value
  defp non_empty(_value), do: nil

  defp narrow(query, {:digest, digest}),
    do: Ash.Query.filter(query, exists(stages, manifest_digest == ^digest))

  # The runs with a stage that hit the wall in the period: of the role and
  # under the digest when the link names them.
  defp narrow(query, {:wall, %{code: code, from: from, to: to} = wall}) do
    stage =
      expr(started_at >= ^from and started_at < ^to and exists(walls, code == ^code))
      |> and_stage(:role, wall.role)
      |> and_stage(:manifest_digest, wall.digest)

    Ash.Query.filter(query, exists(stages, ^stage))
  end

  defp narrow(query, :none), do: query

  defp and_stage(stage, _field, nil), do: stage
  defp and_stage(stage, field, value), do: expr(^stage and ^ref(field) == ^value)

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
      <div id="runs" class="space-y-6">
        <.page_header title="Runs" class="space-y-1">
          <p id="runs-filter" class="text-sm text-base-content/70">{describe(@filter)}</p>
        </.page_header>

        <.card :if={@filter == {:wall_kind, :invariant}}>
          <p :if={@walls == []} class="text-base-content/60">No invariant broken.</p>
          <.table
            :if={@walls != []}
            id="wall-rows"
            rows={@walls}
            class="table table-sm"
            row_attrs={
              fn wall ->
                %{"id" => "wall-#{wall.id}", "data-wall" => wall.code, "data-run" => wall.run_id}
              end
            }
          >
            <:col :let={wall} label="Wall" attrs={%{"class" => "font-medium"}}>{wall.code}</:col>
            <:col :let={wall} label="Run">
              <.link navigate={~p"/runs/#{wall.run_id}"} class="link font-mono">
                {Links.short(wall.run_id)}
              </.link>
            </:col>
            <:col :let={wall} label="Detected">{Format.precise(wall.detected_at)}</:col>
            <:col :let={wall} label="Repaired">
              {if wall.repaired_at, do: Format.precise(wall.repaired_at), else: "—"}
            </:col>
            <:col :let={wall} label="Count">{wall.detail["count"]}</:col>
          </.table>
        </.card>

        <.card :if={@filter != {:wall_kind, :invariant}}>
          <p :if={@runs == []} class="text-base-content/60">No run matches.</p>
          <.table
            :if={@runs != []}
            id="run-rows"
            rows={@runs}
            class="table table-sm"
            row_attrs={fn run -> %{"id" => "run-#{run.id}", "data-run" => run.id} end}
          >
            <:col :let={run} label="Run">
              <.link navigate={~p"/runs/#{run.id}"} class="link font-mono">
                {Links.short(run.id)}
              </.link>
            </:col>
            <:col :let={run} label="State">{run.state}{cause(run.terminal_cause)}</:col>
            <:col :let={run} label="Started">
              {Format.precise(run.started_at || run.inserted_at)}
            </:col>
            <:col :let={run} label="Tenant"><Links.tenant item={run} /></:col>
          </.table>
        </.card>
      </div>
    </Layouts.admin>
    """
  end

  defp describe(:none), do: "The latest runs."

  defp describe({:wall_kind, :invariant}),
    do: "The invariant walls: rules of work in flight found broken, newest first."

  defp describe({:digest, digest}), do: "Runs with a stage under configuration #{digest}."

  defp describe({:wall, %{code: code, role: role, digest: digest, period: period}}) do
    under = if digest, do: " under configuration #{digest}", else: ""
    "Runs with #{role || "a"} stage started in the last #{period}#{under} that hit #{code}."
  end

  defp cause(nil), do: ""
  defp cause(cause), do: " · " <> TerminalCause.label(cause)
end
