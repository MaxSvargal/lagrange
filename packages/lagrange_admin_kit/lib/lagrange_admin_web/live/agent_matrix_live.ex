defmodule LagrangeAdminWeb.AgentMatrixLive do
  @moduledoc """
  `/agents`: the effective profile of every subject (`admin-console/FR-024`).

  A row per role, pass, call, lane and lane method; a column per plan, and
  per tenant that has a layer. Each cell is `Lagrange.Engine.Profiles.resolve/2`
  in that column's `Loader.context/2`, the resolver a launch calls, so it
  cannot show a value a launch would not use. Each value names the layer that
  set it, or the plan cap that clamped it. Each row links to the agent's
  page and its prompt (`admin-console/FR-041`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Profiles.Subjects
  alias LagrangeAdminWeb.AgentsLive.Provenance

  @plans Lagrange.Tenancy.Plans.keys()
  @fields [tier: "Tier", ladder: "Efforts", max_turns: "Turns", tools: "Tools"]

  @impl true
  def mount(_params, _session, socket) do
    operator = socket.assigns.current_user
    columns = Enum.map(@plans, &plan_column/1) ++ tenant_columns(operator)
    subjects = Subjects.roles() ++ Subjects.items()

    {:ok,
     assign(socket,
       page_title: "Agents",
       subjects: subjects,
       prompts: Map.new(subjects, &{&1, LagrangeAdminWeb.PromptLive.Index.for_agent(&1)}),
       columns: columns,
       cells: cells(subjects, columns)
     )}
  end

  defp plan_column(plan), do: %{id: "plan:#{plan}", label: "#{plan} plan", scope: %{plan: plan}}

  # The tenants that have a current layer, by name; one column each.
  defp tenant_columns(operator) do
    ids =
      Lagrange.Engine.current_profile_layers!(
        actor: operator,
        query: [filter: [scope_kind: :tenant], select: [:scope_key], distinct: [:scope_key]]
      )
      |> Enum.map(& &1.scope_key)

    names =
      if ids == [],
        do: %{},
        else:
          Lagrange.Tenancy.list_tenants!(
            actor: operator,
            query: [filter: [id: [in: ids]], select: [:id, :name]]
          )
          |> Map.new(&{&1.id, &1.name})

    for id <- Enum.sort(ids) do
      %{id: "tenant:#{id}", label: names[id] || id, scope: %{tenant_id: id}}
    end
  end

  # One context per column, every subject's layers read at once; then each
  # cell is the pure resolve of its subject in that context.
  defp cells(subjects, columns) do
    for column <- columns,
        context = Loader.context(column.scope, nil),
        subject <- subjects,
        into: %{} do
      {{subject, column.id}, Profiles.resolve(subject, context)}
    end
  end

  defp fields, do: @fields

  defp shown(resolved, :tier), do: "#{resolved.tier} (#{resolved.model || "unbound"})"
  defp shown(resolved, field), do: Provenance.value(Map.fetch!(resolved.profile, field))

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin_page
      socket={@socket}
      flash={@flash}
      fluid?={true}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      step_up={assigns[:step_up]}
    >
      <div id="agent-matrix" class="space-y-4">
        <.page_header title="Agents">
          <nav class="flex gap-4 text-sm">
            <.link navigate={~p"/agents/tiers"} class="link">Model tiers</.link>
            <.link navigate={~p"/agents/images"} class="link">Image models</.link>
            <.link navigate={~p"/agents/profiles/image.generate"} class="link">Image settings</.link>
            <.link navigate={~p"/agents/caps"} class="link">Plan caps</.link>
            <.link navigate={~p"/agents/prompts"} class="link">Prompts</.link>
          </nav>
        </.page_header>
        <p class="text-sm text-base-content/70">
          What each agent runs with now, per plan and per tenant with its own layer, and where each value comes from.
        </p>

        <div class="overflow-x-auto">
          <table id="matrix" class="table table-sm align-top">
            <thead>
              <tr>
                <th>Subject</th>
                <th :for={column <- @columns} data-column={column.id}>{column.label}</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={subject <- @subjects} data-subject={subject}>
                <th class="align-top">
                  <.link navigate={~p"/agents/profiles/#{subject}"} class="link" data-link="agent">
                    {subject}
                  </.link>
                  <div class="flex gap-2 text-xs font-normal">
                    <.link navigate={~p"/agents/profiles/#{subject}"} class="link">Agent page</.link>
                    <.link
                      :if={@prompts[subject]}
                      navigate={~p"/agents/prompts/#{@prompts[subject]}"}
                      class="link"
                      data-link="prompt"
                    >
                      Prompt
                    </.link>
                  </div>
                </th>
                <td :for={column <- @columns} data-column={column.id} class="align-top">
                  <dl class="space-y-1 text-xs">
                    <div :for={{field, label} <- fields()} data-field={field}>
                      <dt class="inline font-semibold">{label}:</dt>
                      <dd class="inline">{shown(@cells[{subject, column.id}], field)}</dd>
                      <dd class="text-base-content/60" data-source>
                        {Provenance.describe(@cells[{subject, column.id}].provenance[field])}
                      </dd>
                    </div>
                  </dl>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </Layouts.admin_page>
    """
  end
end
