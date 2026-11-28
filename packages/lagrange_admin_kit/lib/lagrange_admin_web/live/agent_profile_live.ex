defmodule LagrangeAdminWeb.AgentProfileLive do
  @moduledoc """
  `/agents/profiles/:subject`: one agent's page (`admin-console/FR-040`,
  `admin-console/FR-042`, `admin-console/FR-023`). Sections: Overview,
  Prompt, Model, Tools, Variants (the profile layers) and Metrics.

  Every operator reads it; an operator granted `configures_agents?` also
  gets the controls. Each control publishes through
  `Lagrange.Engine.publish_profile_layer/2` or `Lagrange.Engine.Profiles.Registry`
  as the operator, so the resource's policy refuses anyone else.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  on_mount({LagrangeAdminWeb.AgentWriter, :guard})

  require Ash.Query
  require Logger

  alias Lagrange.Engine.Atlas
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Profiles.Registry
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.Profiles.ToolCatalog
  alias Lagrange.ModelAccess.Catalog
  alias LagrangeAdminWeb.AgentsLive.Provenance
  alias LagrangeAdminWeb.AgentsLive.SettingsForm
  alias LagrangeAdminWeb.AtlasLive
  alias LagrangeAdminWeb.Format
  alias LagrangeAdminWeb.PromptLive

  @form_fields ~w(tier fallback_tier ladder max_turns tools platform_tools web_fetch)a
  @sections [
    {"overview", "Overview"},
    {"prompt", "Prompt"},
    {"model", "Model"},
    {"tools", "Tools"},
    {"variants", "Variants"},
    {"metrics", "Metrics"}
  ]

  @impl true
  def mount(%{"subject" => subject}, _session, socket) do
    if Subjects.valid?(subject) do
      {:ok,
       socket
       |> assign(page_title: "Agent: #{subject}", subject: subject, dialog: nil)
       |> assign(prompt_subject: PromptLive.Index.for_agent(subject))
       |> assign_async(:overview, fn -> {:ok, %{overview: atlas_overview(subject)}} end)
       |> assign_metrics()
       |> load()}
    else
      {:ok,
       socket
       |> put_flash(:error, "There is no agent subject #{subject}.")
       |> push_navigate(to: ~p"/agents")}
    end
  end

  defp load(socket) do
    %{subject: subject, current_user: operator} = socket.assigns
    rows = Lagrange.Engine.profile_layer_history!(subject, actor: operator)
    inherited = Profiles.resolve(subject, Loader.context(nil, subject))

    socket
    |> assign(
      layers: layers(rows),
      authors: authors(rows, operator),
      inherited: inherited
    )
    |> assign_tools_form("global", "")
  end

  defp atlas_overview(subject) do
    id =
      case Subjects.kind(subject) do
        :role -> subject |> Subjects.role() |> to_string()
        :item -> "designer"
        _other -> nil
      end

    with id when is_binary(id) <- id,
         %Atlas{} = atlas <- Atlas.build(),
         %{} = node <- Atlas.node(atlas, id) do
      %{node: node, stage_count: length(atlas.stages)}
    else
      _none -> nil
    end
  rescue
    _unbuildable -> nil
  end

  defp assign_metrics(socket) do
    %{subject: subject, current_user: operator} = socket.assigns
    socket = assign(socket, metrics: :loading, tool_calls: [])

    if connected?(socket),
      do: start_async(socket, :metrics, fn -> metrics_row(subject, operator) end),
      else: socket
  end

  defp metrics_row(subject, operator) do
    to = DateTime.utc_now()

    with role when not is_nil(role) <- Subjects.role(subject),
         {:ok, rows} <-
           Lagrange.Engine.stage_performance(DateTime.add(to, -30, :day), to, nil,
             actor: operator
           ),
         %{} = row <- Enum.find(rows, &(&1.role == role)) do
      row
    else
      _none -> nil
    end
  end

  @impl true
  def handle_async(:metrics, {:ok, row}, socket),
    do: {:noreply, assign(socket, metrics: row, tool_calls: (row && Map.get(row, :tools)) || [])}

  def handle_async(:metrics, {:exit, reason}, socket) do
    Logger.warning("agent metrics read failed: #{inspect(reason)}")
    {:noreply, assign(socket, metrics: :error)}
  end

  # The history read sorts by layer and then version, newest first, so each
  # layer's versions are one run of rows.
  defp layers(rows) do
    rows
    |> Enum.chunk_by(&{&1.scope_kind, &1.scope_key})
    |> Enum.map(fn [current | _older] = versions ->
      %{
        scope_kind: current.scope_kind,
        scope_key: current.scope_key,
        current: current,
        versions: with_diffs(versions)
      }
    end)
  end

  defp with_diffs(versions) do
    versions
    |> Enum.zip(tl(versions) ++ [nil])
    |> Enum.map(fn {version, previous} -> {version, diff(previous, version)} end)
  end

  defp diff(previous, version) do
    before = if previous, do: previous.settings || %{}, else: %{}
    now = version.settings || %{}

    fields =
      for key <- Enum.sort(Enum.uniq(Map.keys(before) ++ Map.keys(now))),
          before[key] != now[key],
          do: {key, before[key], now[key]}

    if previous && previous.retired != version.retired,
      do: fields ++ [{"retired", previous.retired, version.retired}],
      else: fields
  end

  # One read for every author on the page; the shipped seed's author is the
  # platform.
  defp authors(rows, operator) do
    ids = rows |> Enum.map(& &1.author_id) |> Enum.uniq()

    Lagrange.Operators.Operator
    |> Ash.Query.filter(id in ^ids)
    |> Ash.Query.select([:id, :email])
    |> Ash.read(actor: operator)
    |> case do
      {:ok, operators} -> Map.new(operators, &{&1.id, to_string(&1.email)})
      {:error, _error} -> %{}
    end
  end

  ## Tools

  # The editor starts from the layer at the chosen scope when it sets tools,
  # else from what the subject inherits.
  defp assign_tools_form(socket, kind, key) do
    settings = current_settings(socket, kind, key)
    profile = socket.assigns.inherited.profile

    builtin =
      case Map.get(settings, "tools", profile.tools) do
        :default -> ToolCatalog.harness_default()
        tools when is_list(tools) -> tools
        _other -> []
      end

    platform =
      Map.get(settings, "platform_tools", profile.platform_tools) --
        forbidden(socket.assigns.subject)

    form =
      to_form(
        %{
          "scope_kind" => kind,
          "scope_key" => key,
          "builtin" => builtin,
          "platform" => platform,
          "note" => ""
        },
        as: :tools
      )

    assign(socket, tools_form: form)
  end

  defp forbidden(subject),
    do:
      Enum.map(ToolCatalog.platform(), & &1.name) -- ToolCatalog.grantable_platform_tools(subject)

  defp current_settings(socket, kind, key) do
    case Enum.find(socket.assigns.layers, &same_layer?(&1, kind, key)) do
      %{current: %{retired: false, settings: settings}} -> settings || %{}
      _none_or_retired -> %{}
    end
  end

  defp selected(list) when is_list(list), do: Enum.reject(list, &(&1 == ""))
  defp selected(_none), do: []

  ## Events

  @impl true
  def handle_event("new", _params, socket),
    do: {:noreply, open_publish(socket, "global", "", %{})}

  def handle_event("edit", %{"scope_kind" => kind} = params, socket) do
    key = params["scope_key"] || ""
    {:noreply, open_publish(socket, kind, key, current_settings(socket, kind, key))}
  end

  def handle_event(
        "change",
        %{"layer" => params},
        %{assigns: %{dialog: %{kind: :publish}}} = socket
      ),
      do: {:noreply, assign(socket, dialog: %{socket.assigns.dialog | form: layer_form(params)})}

  def handle_event("publish", %{"layer" => params}, socket) do
    operator = socket.assigns.current_user

    result =
      with {:ok, settings} <- SettingsForm.to_settings(params) do
        Lagrange.Engine.publish_profile_layer(
          %{
            subject: socket.assigns.subject,
            scope_kind: params["scope_kind"],
            scope_key: blank(params["scope_key"]),
            settings: settings,
            note: params["note"] || ""
          },
          actor: operator
        )
      end

    case result do
      {:ok, layer} ->
        {:noreply, done(socket, "Published version #{layer.version}.")}

      {:error, error} ->
        dialog = %{socket.assigns.dialog | form: layer_form(params), error: message(error)}
        {:noreply, assign(socket, dialog: dialog)}
    end
  end

  def handle_event("tools-change", %{"tools" => params}, socket) do
    kind = params["scope_kind"] || "global"
    key = params["scope_key"] || ""
    form = socket.assigns.tools_form

    if {kind, key} == {form.params["scope_kind"], form.params["scope_key"]} do
      params = Map.merge(form.params, Map.take(params, ~w(builtin platform note)))
      {:noreply, assign(socket, tools_form: to_form(params, as: :tools))}
    else
      {:noreply, assign_tools_form(socket, kind, key)}
    end
  end

  def handle_event("save-tools", %{"tools" => params}, socket) do
    %{subject: subject, current_user: operator, inherited: inherited} = socket.assigns
    kind = params["scope_kind"] || "global"
    key = params["scope_key"] || ""
    builtin = selected(params["builtin"])
    all = ToolCatalog.harness_default()

    settings =
      socket
      |> current_settings(kind, key)
      |> Map.put("platform_tools", selected(params["platform"]))

    settings =
      if Enum.sort(builtin) == Enum.sort(all) and inherited.profile.tools == :default,
        do: Map.delete(settings, "tools"),
        else: Map.put(settings, "tools", Enum.filter(all, &(&1 in builtin)))

    result =
      Lagrange.Engine.publish_profile_layer(
        %{
          subject: subject,
          scope_kind: kind,
          scope_key: blank(key),
          settings: settings,
          note: params["note"] || ""
        },
        actor: operator
      )

    case result do
      {:ok, layer} ->
        {:noreply, done(socket, "Published the tools as version #{layer.version}.")}

      {:error, error} ->
        {:noreply,
         socket
         |> assign(tools_form: to_form(params, as: :tools))
         |> put_flash(:error, "The tools were not published: #{message(error)}")}
    end
  end

  def handle_event("rollback", %{"id" => id}, socket) do
    case find_version(socket, id) do
      nil -> {:noreply, socket}
      version -> {:noreply, assign(socket, dialog: %{kind: :rollback, row: version, error: nil})}
    end
  end

  def handle_event("retire", %{"scope_kind" => kind} = params, socket) do
    key = params["scope_key"] || ""

    case Enum.find(socket.assigns.layers, &same_layer?(&1, kind, key)) do
      nil ->
        {:noreply, socket}

      layer ->
        {:noreply, assign(socket, dialog: %{kind: :retire, row: layer.current, error: nil})}
    end
  end

  def handle_event(
        "confirm",
        %{"note" => note},
        %{assigns: %{dialog: %{row: row} = dialog}} = socket
      ) do
    opts = [actor: socket.assigns.current_user]

    result =
      case dialog.kind do
        :rollback -> Registry.rollback(row, note, opts)
        :retire -> Registry.retire(row.subject, row.scope_kind, row.scope_key, note, opts)
      end

    case result do
      {:ok, layer} -> {:noreply, done(socket, "Published version #{layer.version}.")}
      {:error, error} -> {:noreply, assign(socket, dialog: %{dialog | error: message(error)})}
    end
  end

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, dialog: nil)}

  defp open_publish(socket, kind, key, settings) do
    params =
      settings
      |> SettingsForm.from_settings()
      |> Map.merge(%{"scope_kind" => kind, "scope_key" => key, "note" => ""})

    assign(socket, dialog: %{kind: :publish, form: layer_form(params), error: nil})
  end

  defp layer_form(params), do: to_form(params, as: :layer)

  defp done(socket, message),
    do: socket |> assign(dialog: nil) |> load() |> put_flash(:info, message)

  defp same_layer?(layer, kind, key),
    do: to_string(layer.scope_kind) == kind and to_string(layer.scope_key || "") == key

  defp find_version(socket, id) do
    Enum.find_value(socket.assigns.layers, fn layer ->
      Enum.find_value(layer.versions, fn {version, _diff} -> if version.id == id, do: version end)
    end)
  end

  defp blank(nil), do: nil
  defp blank(text), do: if(String.trim(text) == "", do: nil, else: String.trim(text))

  defp message(text) when is_binary(text), do: text
  defp message(error), do: Format.error(error)

  ## Rendering

  @impl true
  def render(assigns) do
    assigns = assign(assigns, sections: @sections)

    ~H"""
    <Layouts.admin_page
      socket={@socket}
      flash={@flash}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      step_up={assigns[:step_up]}
    >
      <div id="agent-profile" class="space-y-6" data-subject={@subject}>
        <nav class="flex flex-wrap gap-3 text-sm">
          <.link navigate={~p"/agents"} class="link link-hover text-base-content/70">
            <.icon name="hero-arrow-left" class="size-4" /> Agent matrix
          </.link>
          <.link navigate={~p"/agents/prompts"} class="link link-hover text-base-content/70">
            Prompts
          </.link>
        </nav>

        <.page_header title={"Agent: #{@subject}"}>
          <p :if={!@writer?} id="read-only" class="text-sm text-base-content/70">
            Read only: changing agents needs the agent-configuration permission.
          </p>
        </.page_header>

        <nav id="agent-sections" class="tabs tabs-box w-fit">
          <a :for={{id, label} <- @sections} href={"##{id}"} class="tab">{label}</a>
        </nav>

        <.section id="overview" title="Overview">
          <AtlasLive.Shared.view_result :let={overview} result={@overview}>
            <.overview overview={overview} />
          </AtlasLive.Shared.view_result>
        </.section>

        <.section id="prompt" title="Prompt">
          <p id="prompt-version" data-field="prompt">
            Prompt version: {Provenance.value(@inherited.profile.prompt)}
            <span class="text-base-content/70">
              ({Provenance.describe(@inherited.provenance[:prompt])})
            </span>
            <.override source={@inherited.provenance[:prompt]} />
          </p>
          <ul class="text-sm">
            <li
              :for={{layer, prompt} <- prompt_layers(@layers)}
              data-prompt-layer={layer.scope_kind}
            >
              {layer.scope_kind} layer<span :if={layer.scope_key}> · {layer.scope_key}</span>
              names prompt {prompt}
            </li>
          </ul>
          <.link
            :if={@prompt_subject}
            id="prompt-link"
            navigate={~p"/agents/prompts/#{@prompt_subject}"}
            class="link"
          >
            Open the {@prompt_subject} prompt
          </.link>
          <p :if={!@prompt_subject} class="text-sm text-base-content/60">
            This subject has no prompt declaration of its own.
          </p>
        </.section>

        <.section id="model" title="Model">
          <p class="text-sm text-base-content/70">
            What this agent runs on with no plan or tenant layer: the global layers and the
            shipped defaults. A value set by a layer is marked as an override.
          </p>
          <table id="inherited" class="table table-sm">
            <tbody>
              <tr :for={field <- fields()} data-field={field}>
                <th class="w-40">{field}</th>
                <td>{Provenance.value(Map.get(@inherited.profile, field))}</td>
                <td class="text-base-content/70">
                  {Provenance.describe(@inherited.provenance[field])}
                  <.override source={@inherited.provenance[field]} />
                </td>
              </tr>
            </tbody>
          </table>
          <table id="resolved-model" class="table table-sm">
            <tbody>
              <tr data-field="model">
                <th class="w-40">model</th>
                <td>{Provenance.value(@inherited.model)}</td>
                <td class="text-base-content/70">bound to tier {@inherited.tier}</td>
              </tr>
              <tr data-field="fallback_model">
                <th>fallback model</th>
                <td>{Provenance.value(@inherited.fallback_model)}</td>
                <td class="text-base-content/70">
                  bound to tier {Provenance.value(@inherited.fallback_tier)}
                </td>
              </tr>
              <tr data-field="effort">
                <th>effort</th>
                <td>{Provenance.value(@inherited.effort)}</td>
                <td></td>
              </tr>
            </tbody>
          </table>
        </.section>

        <.section id="tools" title="Tools">
          <.tools
            subject={@subject}
            inherited={@inherited}
            writer?={@writer?}
            form={@tools_form}
          />
        </.section>

        <.section id="variants" title="Variants">
          <p class="text-sm text-base-content/70">
            Each layer sets fields for every run, a plan, a tenant, a route or an arm.
          </p>
          <div :if={@writer?}>
            <.button id="publish-new" phx-click="new">Publish a layer</.button>
          </div>

          <.publish_form
            :if={@writer? and match?(%{kind: :publish}, @dialog)}
            dialog={@dialog}
            inherited={@inherited}
          />
          <.note_form
            :if={@writer? and match?(%{kind: k} when k in [:rollback, :retire], @dialog)}
            dialog={@dialog}
          />

          <p :if={@layers == []} id="no-layers" class="text-base-content/60">
            No layer: {@subject} runs on its shipped defaults.
          </p>

          <.layer
            :for={layer <- @layers}
            layer={layer}
            writer?={@writer?}
            authors={@authors}
          />
        </.section>

        <.section id="metrics" title="Metrics">
          <.metrics metrics={@metrics} tool_calls={@tool_calls} />
        </.section>
      </div>
    </Layouts.admin_page>
    """
  end

  attr(:id, :string, required: true)
  attr(:title, :string, required: true)
  slot(:inner_block, required: true)

  defp section(assigns) do
    ~H"""
    <section id={@id} class="card bg-base-100 shadow-sm scroll-mt-4">
      <div class="card-body space-y-3">
        <h2 class="card-title">{@title}</h2>
        {render_slot(@inner_block)}
      </div>
    </section>
    """
  end

  attr(:source, :any, required: true)

  defp override(assigns) do
    ~H"""
    <span :if={override?(@source)} class="badge badge-warning badge-sm" data-override>
      override
    </span>
    <span
      :if={@source && @source.clamped_from}
      class="badge badge-ghost badge-sm"
      data-clamped
    >
      lowered from {Provenance.value(@source.clamped_from)} by the plan cap
    </span>
    """
  end

  defp override?(%{scope: scope}), do: scope != :default
  defp override?(_none), do: false

  attr(:overview, :any, required: true)

  defp overview(%{overview: nil} = assigns) do
    ~H"""
    <p class="text-sm text-base-content/60">
      This subject is not a pipeline stage of its own; it configures part of one.
    </p>
    """
  end

  defp overview(assigns) do
    ~H"""
    <dl class="grid gap-x-6 gap-y-2 sm:grid-cols-[10rem_1fr] text-sm">
      <dt class="font-medium">Job</dt>
      <dd data-overview="job">{@overview.node.job || "—"}</dd>
      <dt class="font-medium">Place in the pipeline</dt>
      <dd data-overview="passes">
        <ul>
          <li :for={pass <- @overview.node.passes} data-pass={pass.id}>
            Stage {pass.index + 1} of {@overview.stage_count}: {pass.id}
            <span :if={pass.next} class="text-base-content/70">→ {Provenance.value(pass.next)}</span>
          </li>
          <li :if={@overview.node.passes == []}>Runs inside the design selection.</li>
        </ul>
      </dd>
      <dt class="font-medium">Reads</dt>
      <dd data-overview="reads">
        <span :for={path <- @overview.node.reads} class="badge badge-ghost mr-1">{path}</span>
        <span :if={@overview.node.reads == []}>—</span>
      </dd>
      <dt class="font-medium">Artifacts</dt>
      <dd data-overview="artifacts">
        <span :for={artifact <- @overview.node.artifacts} class="badge badge-ghost mr-1">
          {artifact_label(artifact)}
        </span>
        <span :if={@overview.node.artifacts == []}>—</span>
      </dd>
    </dl>
    """
  end

  defp artifact_label({name, {part, _opts}}), do: "#{name}: #{part}"
  defp artifact_label({name, part}), do: "#{name}: #{part}"
  defp artifact_label(other), do: inspect(other)

  attr(:subject, :string, required: true)
  attr(:inherited, :any, required: true)
  attr(:writer?, :boolean, required: true)
  attr(:form, :any, required: true)

  defp tools(assigns) do
    profile = assigns.inherited.profile

    assigns =
      assign(assigns,
        default?: profile.tools == :default,
        active_builtin:
          if(profile.tools == :default, do: ToolCatalog.harness_default(), else: profile.tools),
        active_platform: profile.platform_tools,
        builtin: ToolCatalog.builtin(),
        platform: ToolCatalog.platform()
      )

    ~H"""
    <p class="text-sm text-base-content/70">
      Built-in tools come with the Claude Code CLI; platform tools are served to it over MCP
      and stay within the stage's grant.
      <span :if={@default?} id="harness-default" class="badge badge-info badge-sm">
        harness default: every built-in tool
      </span>
    </p>
    <.form
      :if={@writer?}
      for={@form}
      id="tools-form"
      phx-change="tools-change"
      phx-submit="save-tools"
    >
      <div class="grid gap-x-4 sm:grid-cols-2">
        <.input
          field={@form[:scope_kind]}
          type="select"
          label="Scope"
          options={Enum.map(Profiles.operator_scopes(), &{&1, &1})}
        />
        <.input field={@form[:scope_key]} label="Scope key (blank for global)" />
      </div>
      <.tool_table
        tools={@builtin}
        subject={@subject}
        active={@active_builtin}
        default?={@default?}
        input={{"tools[builtin][]", @form.params["builtin"] || []}}
      />
      <.tool_table
        tools={@platform}
        subject={@subject}
        active={@active_platform}
        default?={false}
        input={{"tools[platform][]", @form.params["platform"] || []}}
      />
      <.input field={@form[:note]} type="textarea" label="Note (required): why" />
      <button type="submit" class="btn btn-primary" data-action="save-tools">
        Publish the tools
      </button>
    </.form>
    <div :if={!@writer?} id="tools-list">
      <.tool_table
        tools={@builtin}
        subject={@subject}
        active={@active_builtin}
        default?={@default?}
        input={nil}
      />
      <.tool_table
        tools={@platform}
        subject={@subject}
        active={@active_platform}
        default?={false}
        input={nil}
      />
    </div>
    """
  end

  attr(:tools, :list, required: true)
  attr(:subject, :string, required: true)
  attr(:active, :list, required: true)
  attr(:default?, :boolean, required: true)
  attr(:input, :any, required: true)

  defp tool_table(assigns) do
    ~H"""
    <input :if={@input} type="hidden" name={elem(@input, 0)} value="" />
    <table class="table table-sm">
      <thead>
        <tr>
          <th></th><th>Tool</th><th>Harness</th><th>What it does</th><th>Now</th>
        </tr>
      </thead>
      <tbody>
        <tr
          :for={tool <- @tools}
          data-tool={tool.name}
          data-harness={tool.harness}
          data-refused={refusal(@subject, tool)}
        >
          <td class="w-8">
            <input
              :if={@input}
              type="checkbox"
              class="checkbox checkbox-sm"
              name={elem(@input, 0)}
              value={tool.name}
              checked={tool.name in elem(@input, 1) and is_nil(refusal(@subject, tool))}
              disabled={not is_nil(refusal(@subject, tool))}
            />
          </td>
          <td class="font-mono">{tool.name}</td>
          <td>{ToolCatalog.harness_label(tool.harness)}</td>
          <td class="text-sm">
            {tool.description}
            <span :if={refusal(@subject, tool)} class="block text-warning" data-reason>
              Not available: {refusal(@subject, tool)}.
            </span>
          </td>
          <td>
            <span :if={tool.name in @active} class="badge badge-success badge-sm">on</span>
            <span
              :if={tool.name in @active and @default?}
              class="badge badge-info badge-sm"
              data-default="harness"
            >
              harness default
            </span>
          </td>
        </tr>
      </tbody>
    </table>
    """
  end

  defp refusal(subject, %{harness: :platform_mcp, name: name}),
    do: ToolCatalog.refusal(subject, name)

  defp refusal(_subject, _tool), do: nil

  attr(:layer, :map, required: true)
  attr(:writer?, :boolean, required: true)
  attr(:authors, :map, required: true)

  defp layer(assigns) do
    ~H"""
    <section
      id={"layer-#{@layer.scope_kind}-#{@layer.scope_key || "all"}"}
      data-scope={@layer.scope_kind}
      class="space-y-2 border-t border-base-200 pt-3"
    >
      <header class="flex flex-wrap items-baseline gap-3">
        <h3 class="font-semibold">
          {@layer.scope_kind} layer<span :if={@layer.scope_key}> · {@layer.scope_key}</span>
        </h3>
        <span :if={@layer.current.retired} class="badge badge-ghost">retired</span>
        <span class="grow"></span>
        <.button
          :if={@writer?}
          phx-click="edit"
          phx-value-scope_kind={@layer.scope_kind}
          phx-value-scope_key={@layer.scope_key}
          data-action="edit"
        >
          Publish a new version
        </.button>
        <.button
          :if={@writer? and not @layer.current.retired}
          phx-click="retire"
          phx-value-scope_kind={@layer.scope_kind}
          phx-value-scope_key={@layer.scope_key}
          data-action="retire"
        >
          Retire
        </.button>
      </header>

      <table class="table table-sm">
        <thead>
          <tr>
            <th>Version</th><th>Changes</th><th>Note</th><th>Author</th><th>Published</th><th></th>
          </tr>
        </thead>
        <tbody>
          <tr
            :for={{version, diff} <- @layer.versions}
            id={"version-#{version.id}"}
            data-version={version.version}
          >
            <td>
              v{version.version}
              <span :if={version.rolled_back_from} class="text-xs text-base-content/60">
                (v{version.rolled_back_from} again)
              </span>
            </td>
            <td>
              <ul class="text-sm">
                <li :for={{field, from, to} <- diff} data-diff={field}>
                  {field}: <span class="line-through text-base-content/50">{shown(from)}</span>
                  → <span>{shown(to)}</span>
                </li>
                <li :if={diff == []} class="text-base-content/60">no change</li>
              </ul>
            </td>
            <td>{version.note}</td>
            <td>{Map.get(@authors, version.author_id, "the platform")}</td>
            <td>{Format.datetime(version.inserted_at)}</td>
            <td>
              <.button
                :if={@writer? and version.id != @layer.current.id}
                phx-click="rollback"
                phx-value-id={version.id}
                data-action="rollback"
              >
                Roll back to this
              </.button>
            </td>
          </tr>
        </tbody>
      </table>
    </section>
    """
  end

  attr(:metrics, :any, required: true)
  attr(:tool_calls, :list, required: true)

  defp metrics(assigns) do
    ~H"""
    <p :if={@metrics == :loading} id="metrics-loading" class="text-sm text-base-content/60">
      Reading the last 30 days…
    </p>
    <div :if={@metrics == :error} id="metrics-error" role="alert" class="alert alert-warning">
      The last 30 days could not be read. Reload the page to try again.
    </div>
    <p :if={is_nil(@metrics)} id="no-metrics" class="text-sm text-base-content/60">
      No stage of this agent ran in the last 30 days.
    </p>
    <dl
      :if={is_map(@metrics)}
      id="agent-metrics"
      class="grid gap-x-6 gap-y-1 sm:grid-cols-[12rem_1fr] text-sm"
    >
      <dt>Stages (30 days)</dt>
      <dd data-metric="stages">{metric(@metrics, :stages)}</dd>
      <dt>Completed</dt>
      <dd data-metric="completed">{metric(@metrics, :completed)}</dd>
      <dt>Median input tokens</dt>
      <dd data-metric="p50_input_tokens">{metric(@metrics, :p50_input_tokens)}</dd>
      <dt>Median output tokens</dt>
      <dd data-metric="p50_output_tokens">{metric(@metrics, :p50_output_tokens)}</dd>
      <dt>Median turns</dt>
      <dd data-metric="p50_turns">{metric(@metrics, :p50_turns)}</dd>
      <dt>Wall rate</dt>
      <dd data-metric="wall_rate">{metric(@metrics, :wall_rate)}</dd>
      <dt>Median cost (USD)</dt>
      <dd data-metric="p50_cost_usd">{metric(@metrics, :p50_cost_usd)}</dd>
    </dl>
    <p :if={@tool_calls != []} id="tools-most-called" class="text-sm">
      Most called by this role in the last 30 days:
      <span :for={tool <- @tool_calls} data-tool={tool.name} class="badge badge-ghost mr-1">
        {tool.name} {tool.calls}
      </span>
    </p>
    """
  end

  defp metric(row, key) do
    case Map.get(row, key) do
      nil -> "—"
      value when is_float(value) -> :erlang.float_to_binary(value, decimals: 2)
      value -> to_string(value)
    end
  end

  attr(:dialog, :map, required: true)
  attr(:inherited, :any, required: true)

  defp publish_form(assigns) do
    ~H"""
    <section id="publish" class="space-y-2">
      <h3 class="font-semibold">Publish a layer</h3>
      <p class="text-sm text-base-content/70">
        A blank field is inherited. Lists are comma-separated: a ladder as <code>medium, high:reasoning</code>, tools as <code>Read, Grep</code>,
        <code>none</code>
        for an empty list.
      </p>
      <.form for={@dialog.form} id="publish-form" phx-change="change" phx-submit="publish">
        <div class="grid gap-x-4 sm:grid-cols-2">
          <.input
            field={@dialog.form[:scope_kind]}
            type="select"
            label="Scope"
            options={Enum.map(Profiles.operator_scopes(), &{&1, &1})}
          />
          <.input
            field={@dialog.form[:scope_key]}
            label="Scope key (the plan, tenant id, route or arm; blank for global)"
          />
          <.input
            field={@dialog.form[:tier]}
            type="select"
            label={"Tier (inherits #{Provenance.value(@inherited.profile.tier)})"}
            prompt="inherit"
            options={Catalog.tiers()}
          />
          <.input
            field={@dialog.form[:fallback_tier]}
            type="select"
            label={"Fallback tier (inherits #{Provenance.value(@inherited.profile.fallback_tier)})"}
            prompt="inherit"
            options={Catalog.tiers()}
          />
          <.input
            field={@dialog.form[:ladder]}
            label={"Effort ladder (inherits #{Provenance.value(@inherited.profile.ladder)})"}
          />
          <.input
            field={@dialog.form[:max_turns]}
            label={"Turns (inherits #{Provenance.value(@inherited.profile.max_turns)})"}
          />
          <.input
            field={@dialog.form[:tools]}
            label={"Built-in tools (inherits #{Provenance.value(@inherited.profile.tools)})"}
          />
          <.input
            field={@dialog.form[:platform_tools]}
            label={"Platform tools (inherits #{Provenance.value(@inherited.profile.platform_tools)})"}
          />
          <.input
            field={@dialog.form[:web_fetch]}
            type="select"
            label={"Web fetch (inherits #{Provenance.value(@inherited.profile.web_fetch)})"}
            prompt="inherit"
            options={~w(first_reader always never)}
          />
        </div>
        <.input
          field={@dialog.form[:other]}
          type="textarea"
          label="Other settings (escalation, prompt) as a JSON object"
        />
        <.input field={@dialog.form[:note]} type="textarea" label="Note (required): why" />
        <p :if={@dialog.error} id="publish-error" class="text-error">{@dialog.error}</p>
        <div class="flex gap-2">
          <button type="submit" class="btn btn-primary">Publish</button>
          <button type="button" class="btn" phx-click="cancel">Cancel</button>
        </div>
      </.form>
    </section>
    """
  end

  attr(:dialog, :map, required: true)

  defp note_form(assigns) do
    ~H"""
    <section id="confirm" class="space-y-2">
      <h3 :if={@dialog.kind == :rollback} class="font-semibold">
        Roll back to v{@dialog.row.version}
      </h3>
      <h3 :if={@dialog.kind == :retire} class="font-semibold">Retire this layer</h3>
      <p class="text-sm text-base-content/70">
        This publishes a new version; the history only grows.
      </p>
      <form phx-auto-recover="ignore" id="confirm-form" phx-submit="confirm">
        <.input name="note" value="" type="textarea" label="Note (required): why" />
        <p :if={@dialog.error} id="confirm-error" class="text-error">{@dialog.error}</p>
        <div class="flex gap-2">
          <button type="submit" class="btn btn-primary">Publish</button>
          <button type="button" class="btn" phx-click="cancel">Cancel</button>
        </div>
      </form>
    </section>
    """
  end

  defp fields, do: @form_fields

  defp prompt_layers(layers) do
    for layer <- layers,
        prompt = (layer.current.settings || %{})["prompt"],
        not is_nil(prompt),
        do: {layer, prompt}
  end

  defp shown(nil), do: "—"
  defp shown(value), do: Provenance.value(value)
end
