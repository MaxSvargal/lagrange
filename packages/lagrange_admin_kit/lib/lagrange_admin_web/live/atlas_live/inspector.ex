defmodule LagrangeAdminWeb.AtlasLive.Inspector do
  @moduledoc """
  `/agents/map/:subject`: what one agent gets and gives
  (`admin-console/FR-025`): its passes, each input with its producer, its
  output contract with each key's readers, hooks and gates, tools and the
  profile layers that set what it runs with.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias Lagrange.Engine.Atlas
  alias Lagrange.Engine.Profiles
  alias LagrangeAdminWeb.AtlasLive.Shared

  @impl true
  def mount(_params, _session, socket), do: {:ok, socket}

  @impl true
  def handle_params(%{"subject" => subject} = params, _uri, socket) do
    plan = Shared.plan(params)
    pipeline = Shared.pipeline(params)

    {:noreply,
     socket
     |> assign(page_title: "Agent #{subject}", subject: subject, plan: plan)
     |> Shared.assign_view(fn ->
       {context, atlas} = Shared.load(plan, pipeline)
       node = Atlas.node(atlas, subject)
       %{atlas: atlas, node: node, layers: layers(node, context)}
     end)}
  end

  @impl true
  def handle_event("plan", %{"plan" => plan}, socket) do
    to = ~p"/agents/map/#{socket.assigns.subject}?#{[plan: Shared.plan(%{"plan" => plan})]}"
    {:noreply, push_patch(socket, to: to)}
  end

  defp title(%{result: %{node: %{label: label}}}, _subject), do: label
  defp title(_view, subject), do: subject

  defp layers(nil, _context), do: []

  defp layers(node, context),
    do: Profiles.applicable(context.layers, node.profile.subject, context)

  defp outputs(atlas, pass) do
    for key <- pass.output,
        row = Enum.find(atlas.flow, &(&1.producer == pass.id and &1.key == key)),
        do: row
  end

  defp hook_lines(hooks) do
    for {name, value} <- [
          preflight: hooks.preflight,
          after: hooks.after,
          effects: hooks.effects,
          guard: hooks.guard,
          opener: hooks.opener,
          salvage: hooks.salvage
        ],
        value not in [nil, []],
        do: {name, List.wrap(value)}
  end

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
      <div id="atlas-inspector" class="space-y-4">
        <Shared.header current={:inspector} plan={@plan} title={title(@view, @subject)} />
        <Shared.view_result :let={%{atlas: atlas, node: node, layers: layers}} result={@view}>
          <p :if={!node} class="text-error">The agent system has no node named {@subject}.</p>

          <div :if={node} class="space-y-4">
            <.card id="inspector-passes" title="Passes" title_class="text-base" body_class="text-sm">
              <p :if={node.kind == :map}>
                The design lanes run in parallel, one per skill, and end at the design choice.
              </p>
              <ul :if={node.kind == :map} class="flex flex-wrap gap-2">
                <li :for={skill <- node.skills} data-skill={skill.name} class="badge badge-ghost">
                  {skill.label} ({skill.version})
                </li>
              </ul>
              <.table
                :if={node.passes != []}
                id="inspector-passes-rows"
                rows={node.passes}
                class="table table-sm"
                row_attrs={fn pass -> %{"data-pass" => pass.pass || pass.role} end}
              >
                <:col :let={pass} label="Pass">{pass.pass || pass.role}</:col>
                <:col :let={pass} label="Gate">{pass.gate || "none"}</:col>
                <:col :let={pass} label="Next">{pass.next}</:col>
                <:col :let={pass} label="Hooks">
                  <div :for={{name, values} <- hook_lines(pass.hooks)} class="text-xs">
                    <span class="font-semibold">{name}:</span> {Enum.join(values, ", ")}
                  </div>
                </:col>
              </.table>
              <div :if={node.calls != []}>
                <h3 class="font-semibold">Model calls and their template variables</h3>
                <ul>
                  <li :for={call <- node.calls} data-call={call.call}>
                    {call.call}: {Enum.map_join(call.variables, ", ", &to_string/1)}
                  </li>
                </ul>
              </div>
            </.card>

            <.card
              :if={node.reads != []}
              id="inspector-inputs"
              title="Inputs"
              title_class="text-base"
              body_class="text-sm"
            >
              <.table
                id="inspector-inputs-rows"
                rows={node.reads}
                class="table table-sm"
                row_attrs={
                  fn path ->
                    %{
                      "data-read" => path,
                      "data-unmet" => to_string(Atlas.producers(atlas, node.id, path) == [])
                    }
                  end
                }
              >
                <:col :let={path} label="Reads"><code>{path}</code></:col>
                <:col :let={path} label="Produced by">
                  {case Atlas.producers(atlas, node.id, path) do
                    [] -> "nothing earlier produces it"
                    producers -> Enum.join(producers, ", ")
                  end}
                </:col>
              </.table>
            </.card>

            <.card
              :if={node.passes != []}
              id="inspector-outputs"
              title="Output contract"
              title_class="text-base"
              body_class="text-sm"
            >
              <div :for={pass <- node.passes} data-output-pass={pass.id}>
                <h3 :if={length(node.passes) > 1} class="font-semibold">{pass.pass}</h3>
                <.table
                  id="inspector-outputs-rows"
                  rows={outputs(atlas, pass)}
                  class="table table-sm"
                  row_attrs={
                    fn row ->
                      %{"data-output" => row.key, "data-unconsumed" => to_string(row.unconsumed)}
                    end
                  }
                >
                  <:col :let={row} label="Key"><code>{row.key}</code></:col>
                  <:col :let={row} label="Read by">
                    <span :if={row.unconsumed} class="badge badge-warning badge-sm">
                      unconsumed
                    </span>
                    {Enum.join(row.readers, ", ")}
                    <span :if={row.engine} class="text-base-content/70">
                      platform: {row.engine}
                    </span>
                  </:col>
                </.table>
              </div>
            </.card>

            <.card id="inspector-tools" title="Tools" title_class="text-base" body_class="text-sm">
              <p>CLI tools: {Shared.tools(node.profile.tools)}</p>
              <p :if={node.tools == %{}}>No platform tools.</p>
              <ul :if={node.tools != %{}}>
                <li :for={{tool, ceiling} <- Enum.sort(node.tools)} data-tool={tool}>
                  {tool}: at most {ceiling} calls per grant
                </li>
              </ul>
            </.card>

            <.card id="inspector-profile" body_class="text-sm">
              <h2 class="card-title text-base">Profile on the {@plan} plan</h2>
              <p>
                {node.profile.tier} ({node.profile.model || "unbound"}), efforts {Shared.ladder(
                  node.profile.ladder
                )}, prompt {node.profile.prompt}
              </p>
              <p :if={layers == []}>Every value is the shipped default.</p>
              <ul :if={layers != []}>
                <li :for={layer <- layers} data-layer={layer.scope}>
                  <.link navigate={~p"/agents/profiles/#{layer.subject}"} class="link">
                    {layer.scope} layer on {layer.subject}, v{layer.version}
                  </.link>
                </li>
              </ul>
              <.link navigate={~p"/agents/profiles/#{node.profile.subject}"} class="link">
                Open the {node.profile.subject} profile
              </.link>
            </.card>
          </div>
        </Shared.view_result>
      </div>
    </Layouts.admin_page>
    """
  end
end
