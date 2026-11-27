defmodule LagrangeAdminWeb.AtlasLive.Map do
  @moduledoc """
  `/agents/map`: the agent system as the atlas builds it from the code
  (`admin-console/FR-025`, `admin-console/FR-036`, `admin-console/FR-037`):
  a Mermaid diagram with switchable layers, the findings by severity, and one
  card per node with its resolved profile for the chosen plan.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias Lagrange.Engine.Atlas
  alias Lagrange.Engine.Suggestions
  alias LagrangeAdminWeb.AtlasLive.Shared

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, page_title: "System map")}

  @impl true
  def handle_params(params, _uri, socket) do
    plan = Shared.plan(params)
    pipeline = Shared.pipeline(params)
    layers = layers(params)
    operator = socket.assigns.current_user

    {:noreply,
     socket
     |> assign(plan: plan, pipeline: pipeline, layers: layers)
     |> Shared.assign_view(fn ->
       {_context, atlas} = Shared.load(plan, pipeline)
       since = DateTime.add(DateTime.utc_now(), -30, :day)

       %{
         atlas: atlas,
         detailed: Atlas.Mermaid.render(atlas, view: :detailed, layers: layers),
         take_rates: Suggestions.take_rates(since, actor: operator)
       }
     end)}
  end

  @impl true
  def handle_event("plan", %{"plan" => _plan} = params, socket),
    do:
      {:noreply,
       push_patch(socket,
         to: map_path(Shared.plan(params), socket.assigns.layers, Shared.pipeline(params))
       )}

  def handle_event("layers", params, socket) do
    layers = layers(Map.put_new(params, "layers", []))

    {:noreply,
     push_patch(socket, to: map_path(socket.assigns.plan, layers, socket.assigns.pipeline))}
  end

  def handle_event("inspect", %{"id" => id}, socket) do
    case socket.assigns.view.result && Atlas.node(socket.assigns.view.result.atlas, id) do
      nil ->
        {:noreply, socket}

      _node ->
        {:noreply,
         push_navigate(socket, to: inspector(id, socket.assigns.plan, socket.assigns.pipeline))}
    end
  end

  defp map_path(plan, layers, pipeline) do
    query =
      [plan: plan, layers: Enum.map_join(layers, ",", &Atom.to_string/1)] ++
        Shared.pipeline_query(pipeline)

    ~p"/agents/map?#{query}"
  end

  defp layers(%{"layers" => names}) do
    names = if is_binary(names), do: String.split(names, ","), else: names
    for layer <- Atlas.Mermaid.layers(), Atom.to_string(layer) in names, do: layer
  end

  defp layers(_params), do: Atlas.Mermaid.default_layers()

  @severities [error: "Errors", warning: "Warnings", info: "Information"]

  attr :findings, :list, required: true

  @doc "The atlas findings grouped by severity under a count badge."
  def findings(assigns) do
    assigns =
      assign(assigns,
        groups:
          for(
            {severity, label} <- @severities,
            group = Enum.filter(assigns.findings, &(&1.severity == severity)),
            group != [],
            do: {severity, label, group}
          )
      )

    ~H"""
    <.card id="atlas-findings" body_class="gap-3 text-sm">
      <h2 class="card-title text-base">
        Findings
        <span
          id="findings-count"
          data-count={length(@findings)}
          class={["badge", badge(@findings)]}
        >
          {length(@findings)}
        </span>
      </h2>
      <p :if={@findings == []} class="text-base-content/70">
        The stages hand on what they read and every role runs on a bound model.
      </p>
      <div :for={{severity, label, group} <- @groups} data-severity={severity}>
        <h3 class="font-semibold">{label} ({length(group)})</h3>
        <ul class="list-disc pl-5">
          <li :for={finding <- group} data-finding={finding.kind}>
            <span data-field="message">{finding.message}</span>
            <span data-field="remedy" class="text-base-content/70">{finding.remedy}</span>
          </li>
        </ul>
      </div>
    </.card>
    """
  end

  defp badge(findings) do
    cond do
      Enum.any?(findings, &(&1.severity == :error)) -> "badge-error"
      Enum.any?(findings, &(&1.severity == :warning)) -> "badge-warning"
      true -> "badge-ghost"
    end
  end

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :source, :string, required: true
  slot :inner_block

  defp diagram(assigns) do
    ~H"""
    <section
      id={@id}
      class="card bg-base-100 shadow-sm"
      phx-hook=".Mermaid"
      data-source={@source}
      data-module="/assets/js/mermaid.js"
    >
      <div class="card-body gap-2 overflow-x-auto">
        <h2 class="card-title text-base">{@title}</h2>
        {render_slot(@inner_block)}
        <p
          id={"#{@id}-error"}
          data-error
          role="alert"
          class="alert alert-error text-sm"
          hidden
          phx-update="ignore"
        >
        </p>
        <div
          id={"#{@id}-canvas"}
          data-canvas
          phx-update="ignore"
          class="overflow-x-auto rounded-box border border-base-300 bg-base-100 p-4 [&_svg]:mx-auto"
        >
        </div>
        <details class="text-xs">
          <summary>Mermaid source</summary>
          <pre class="whitespace-pre-wrap">{@source}</pre>
        </details>
      </div>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".Mermaid">
        const rgb = (el) => {
          const canvas = document.createElement("canvas")
          canvas.width = canvas.height = 1
          const ctx = canvas.getContext("2d", {willReadFrequently: true})
          const style = getComputedStyle(el)
          return (name) => {
            ctx.clearRect(0, 0, 1, 1)
            ctx.fillStyle = "#888"
            ctx.fillStyle = style.getPropertyValue(name).trim() || "#888"
            ctx.fillRect(0, 0, 1, 1)
            return Array.from(ctx.getImageData(0, 0, 1, 1).data.slice(0, 3))
          }
        }
        const hex = (c) => "#" + c.map((n) => n.toString(16).padStart(2, "0")).join("")
        const mix = (a, b, t) => a.map((x, i) => Math.round(x * t + b[i] * (1 - t)))

        const themed = (el, source) => {
          if (typeof document === "undefined") return {source, config: {}}
          const color = rgb(el)
          const base = color("--color-base-100")
          const tint = (name, t) => hex(mix(color(name), base, t))
          const text = hex(color("--color-base-content"))
          return {
            source: source
              .replace(/tint\((--[\w-]+)(?:,\s*([\d.]+))?\)/g, (_, name, t) => tint(name, t ? +t : 0.16))
              .replace(/var\((--[\w-]+)\)/g, (_, name) => hex(color(name))),
            config: {
              theme: "base",
              fontFamily: getComputedStyle(el).fontFamily,
              themeVariables: {
                fontFamily: getComputedStyle(el).fontFamily,
                fontSize: "13px",
                background: hex(base),
                primaryColor: hex(color("--color-base-200")),
                primaryTextColor: text,
                primaryBorderColor: tint("--color-base-content", 0.35),
                secondaryColor: tint("--color-secondary", 0.12),
                tertiaryColor: hex(base),
                textColor: text,
                lineColor: tint("--color-base-content", 0.45),
                edgeLabelBackground: hex(base),
                clusterBkg: tint("--color-primary", 0.05),
                clusterBorder: tint("--color-primary", 0.35),
                titleColor: text
              },
              flowchart: {
                curve: "basis",
                padding: 14,
                nodeSpacing: 36,
                rankSpacing: 56,
                diagramPadding: 12,
                htmlLabels: true,
                useMaxWidth: false
              }
            }
          }
        }

        export default {
          mounted() {
            this.draw()
            this.retheme = () => { this.drawn = null; this.draw() }
            this.observer = typeof MutationObserver === "undefined" ? null : new MutationObserver(this.retheme)
            this.observer?.observe(document.documentElement, {attributes: true, attributeFilter: ["data-theme"]})
            this.scheme = typeof matchMedia === "undefined" ? null : matchMedia("(prefers-color-scheme: dark)")
            this.scheme?.addEventListener("change", this.retheme)
          },
          updated() { this.draw() },
          destroyed() {
            this.observer?.disconnect()
            this.scheme?.removeEventListener("change", this.retheme)
          },
          async draw() {
            const source = this.el.dataset.source
            if (!source) return
            if (source === this.drawn) return this.failed && this.reveal()
            this.drawn = source
            const module = this.el.dataset.module
            let step = `Loading the Mermaid bundle (${module})`
            try {
              const {default: mermaid} = await import(module)
              step = "Drawing the diagram"
              const {source: drawn, config} = themed(this.el, source)
              mermaid.initialize?.({startOnLoad: false, securityLevel: "strict", ...config})
              const {svg} = await mermaid.render(`${this.el.id}-svg-${Date.now()}`, drawn)
              this.el.querySelector("[data-canvas]").innerHTML = svg
              this.failed = false
              const error = this.el.querySelector("[data-error]")
              error.hidden = true
              error.textContent = ""
            } catch (e) {
              this.failed = true
              this.el.querySelector("[data-canvas]").innerHTML = ""
              const error = this.el.querySelector("[data-error]")
              error.textContent =
                `${step} failed: ${(e && e.message) || e}. The Mermaid source below is the fallback.`
              error.hidden = false
              this.reveal()
            }
          },
          reveal() {
            this.el.querySelector("details")?.setAttribute("open", "")
          }
        }
      </script>
    </section>
    """
  end

  defp inspector(id, plan, pipeline),
    do: ~p"/agents/map/#{id}?#{[plan: plan] ++ Shared.pipeline_query(pipeline)}"

  defp take_rate(rates, role) do
    case Map.get(rates, role) do
      %{offered: offered, taken: taken} when offered > 0 ->
        "#{taken} of #{offered} (#{round(taken * 100 / offered)}%), last 30 days"

      _none ->
        nil
    end
  end

  defp layer_label(:artifacts), do: "Artifacts"
  defp layer_label(:repairs), do: "Repairs"
  defp layer_label(:findings), do: "Findings"
  defp layer_label(:profile), do: "Tier, model, prompt and tools"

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
      <div id="atlas-map" class="space-y-4">
        <Shared.header current={:map} plan={@plan} pipeline={@pipeline} title="System map" />
        <p class="text-sm text-base-content/70">
          The stages, gates and design lanes as the code declares them, with what each runs on the {@plan} plan.
        </p>

        <Shared.view_result :let={view} result={@view}>
          <.findings findings={view.atlas.findings} />

          <.diagram id="atlas-detailed" title="Every pass and gate" source={view.detailed}>
            <form id="layer-switcher" phx-change="layers" class="flex flex-wrap gap-4 text-sm">
              <label :for={layer <- Atlas.Mermaid.layers()} class="flex items-center gap-1">
                <input
                  type="checkbox"
                  name="layers[]"
                  value={layer}
                  checked={layer in @layers}
                  class="checkbox checkbox-xs"
                />
                {layer_label(layer)}
              </label>
            </form>
          </.diagram>

          <.card
            id="atlas-artifacts"
            title="Shared artifacts"
            title_class="text-base"
            body_class="text-sm"
          >
            <.table
              id="atlas-artifacts-rows"
              rows={view.atlas.artifacts}
              class="table table-sm"
              row_attrs={fn artifact -> %{"data-artifact" => artifact.id} end}
            >
              <:col :let={artifact} label="Artifact">{artifact.label}</:col>
              <:col :let={artifact} label="Author">
                <span data-author={artifact.author}>{artifact.author || "none"}</span>
                <span :if={artifact.revised_by} data-revised-by={artifact.revised_by}>
                  (revisions written by the {artifact.revised_by}, by rule)
                </span>
              </:col>
              <:col :let={artifact} label="Proposes changes">
                <span :for={owner <- artifact.proposers} data-proposer={owner} class="mr-2">
                  {owner}
                </span>
              </:col>
              <:col :let={artifact} label="Reads">
                <span :for={owner <- artifact.readers} data-reader={owner} class="mr-2">
                  {owner}
                </span>
              </:col>
            </.table>
          </.card>

          <div id="atlas-nodes" class="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
            <article
              :for={node <- view.atlas.nodes}
              id={"node-#{node.id}"}
              data-node={node.id}
              data-kind={node.kind}
              class="card bg-base-100 shadow-sm"
            >
              <div class="card-body gap-2 text-sm">
                <h2 class="card-title text-base">
                  {node.label}
                </h2>
                <p :if={node.job} data-field="job" class="text-base-content/70">{node.job}</p>
                <ul :if={length(node.passes) > 1} class="flex gap-2" aria-label="Passes">
                  <li :for={pass <- node.passes} data-pass={pass.pass} class="badge badge-ghost">
                    {pass.pass}
                  </li>
                </ul>
                <ul :if={node.skills != []} class="flex flex-wrap gap-2" aria-label="Lane skills">
                  <li :for={skill <- node.skills} data-skill={skill.name} class="badge badge-ghost">
                    {skill.label}
                  </li>
                </ul>
                <dl class="grid grid-cols-[auto_1fr] gap-x-3 gap-y-1">
                  <dt class="font-semibold">Tier</dt>
                  <dd data-field="tier">{node.profile.tier} ({node.profile.model || "unbound"})</dd>
                  <dt class="font-semibold">Efforts</dt>
                  <dd data-field="ladder">{Shared.ladder(node.profile.ladder)}</dd>
                  <dt class="font-semibold">Tools</dt>
                  <dd data-field="tools">{Shared.tools(node.profile.tools)}</dd>
                  <dt class="font-semibold">Platform tools</dt>
                  <dd data-field="platform-tools">{Shared.tools(Map.keys(node.tools))}</dd>
                  <dt class="font-semibold">Prompt</dt>
                  <dd data-field="prompt">{node.profile.prompt}</dd>
                  <dt class="font-semibold">Queue</dt>
                  <dd data-field="queue">{node.queue}</dd>
                  <%= if rate = take_rate(view.take_rates, node.role) do %>
                    <dt class="font-semibold">Suggestions taken</dt>
                    <dd data-field="suggestions-taken">{rate}</dd>
                  <% end %>
                </dl>
                <div class="card-actions text-sm">
                  <.link navigate={inspector(node.id, @plan, @pipeline)} class="link">Inspect</.link>
                  <.link
                    navigate={~p"/agents/profiles/#{node.profile.subject}"}
                    class="link"
                    data-profile
                  >
                    Profile
                  </.link>
                  <.link
                    :if={node.profile.prompt_subject}
                    navigate={~p"/agents/prompts/#{node.profile.prompt_subject}"}
                    class="link"
                    data-prompt
                  >
                    Prompt
                  </.link>
                  <.link
                    :if={node.role}
                    navigate={~p"/performance" <> "#role-#{node.role}"}
                    class="link"
                    data-performance
                  >
                    Performance
                  </.link>
                </div>
              </div>
            </article>
          </div>
        </Shared.view_result>
      </div>
    </Layouts.admin_page>
    """
  end
end
