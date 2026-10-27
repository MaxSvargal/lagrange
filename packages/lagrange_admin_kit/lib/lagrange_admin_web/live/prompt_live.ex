defmodule LagrangeAdminWeb.PromptLive do
  @moduledoc """
  `/agents/prompts/:subject`: one prompt subject's versions, a draft, its
  preview and its diffs (`admin-console/FR-029`, design.md of
  `version-agent-prompts`).

  Every operator sees the versions with author, note and time, and which
  profile layers name each one: a version runs only where a layer names it
  (`agents/FR-280`), so publishing one changes nothing by itself. The draft
  edits layers 1 to 3 only. For a role, the preview renders a call of the
  draft against a recorded stage the operator picks, layer by layer with
  the locked slots labelled by owner and a token estimate each
  (`Lagrange.Engine.Prompt.Preview`); opening a stage's words is a tenant read
  (`operators/FR-004`). For a subject a product's declared preview claims
  (`LagrangeAdminWeb.PromptPreview`), a lane method in the product, the page shows
  everything a call of it is sent as the draft would send it, part by part, with where each
  part is edited (`axonn-admin/FR-051`). An operator granted `configures_agents?` publishes
  the draft with a note, through `Lagrange.Engine.publish_prompt_version/2`,
  whose policy refuses anyone else and whose audit records the note.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  on_mount(
    {LagrangeAdminWeb.AgentWriter,
     {:guard,
      only: ~w(publish), refusal: "Only an operator who configures agents may publish a prompt."}}
  )

  require Ash.Query
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Prompt
  alias Lagrange.Engine.Prompt.Preview
  alias Lagrange.Engine.Prompt.Subject
  alias Lagrange.Operators.Audit
  alias LagrangeAdminWeb.Format
  alias LagrangeAdminWeb.ProductAdmin.Info

  @recent_stages 20

  @impl true
  def mount(%{"subject" => subject}, _session, socket) do
    case Subject.declaration(subject) do
      {:ok, _declaration} ->
        {:ok,
         socket
         |> assign(page_title: "Prompt: #{subject}", subject: subject)
         |> assign(role: role(subject))
         |> assign(shipped: Subject.shipped(subject), preview: nil, preview_error: nil)
         |> assign(stage_id: nil, compare: nil)
         |> load()
         |> start_draft()
         |> assign_lane()
         |> assign_stages()}

      {:error, _reason} ->
        {:ok,
         socket
         |> put_flash(:error, "There is no prompt subject #{subject}.")
         |> push_navigate(to: ~p"/agents")}
    end
  end

  defp role(subject) do
    Enum.find_value(Prompt.roles(), fn {role, _module} ->
      if Atom.to_string(role) == subject, do: role
    end)
  end

  defp load(socket) do
    %{subject: subject, current_user: operator} = socket.assigns
    versions = Engine.prompt_version_history!(subject, actor: operator)

    assign(socket,
      versions: versions,
      authors: authors(versions, operator),
      used_by: used_by(subject, operator)
    )
  end

  defp used_by(subject, operator) do
    case Engine.current_profile_layers(actor: operator) do
      {:ok, layers} ->
        layers
        |> Enum.filter(&(&1.subject == subject and is_integer((&1.settings || %{})["prompt"])))
        |> Enum.group_by(& &1.settings["prompt"], &scope_label/1)

      {:error, _error} ->
        %{}
    end
  end

  defp scope_label(%{scope_kind: kind, scope_key: nil}), do: "#{kind}"
  defp scope_label(%{scope_kind: kind, scope_key: key}), do: "#{kind} #{key}"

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

  defp start_draft(%{assigns: %{versions: versions, shipped: shipped}} = socket) do
    newest = Enum.max_by(versions, & &1.version, fn -> nil end)
    from = newest || shipped

    assign(socket,
      draft: %{
        "identity" => from.identity,
        "methods" => Map.merge(stringify(shipped.methods), stringify(from.methods)),
        "tuned_for" => newest && newest.tuned_for && to_string(newest.tuned_for)
      },
      compare: newest && newest.version
    )
  end

  defp assign_lane(%{assigns: %{subject: subject, draft: draft}} = socket) do
    with %{module: module} <- Info.prompt_preview(Info.configured(), subject),
         {:ok, selected} <- Preview.source(subject, draft),
         {:ok, lane} <- module.render(subject, selected) do
      assign(socket, lane: lane, lane_error: nil)
    else
      nil -> assign(socket, lane: nil, lane_error: nil)
      {:error, reason} -> assign(socket, lane: nil, lane_error: describe(reason))
    end
  end

  defp stringify(methods), do: Map.new(methods, fn {call, text} -> {to_string(call), text} end)

  defp assign_stages(%{assigns: %{role: nil}} = socket),
    do: assign(socket, stages: [], stages_error: false)

  defp assign_stages(%{assigns: %{role: role, current_user: operator}} = socket) do
    socket = assign(socket, stages: [], stages_error: false)

    if connected?(socket),
      do: start_async(socket, :stages, fn -> recent_stages(role, operator) end),
      else: socket
  end

  defp recent_stages(role, operator) do
    Lagrange.Engine.Stage
    |> Ash.Query.filter(role == ^role)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(@recent_stages)
    |> Ash.read!(actor: operator)
  end

  @impl true
  def handle_async(:stages, {:ok, stages}, socket), do: {:noreply, assign(socket, stages: stages)}

  def handle_async(:stages, {:exit, reason}, socket) do
    Logger.warning("recent stages read failed: #{inspect(reason)}")
    {:noreply, assign(socket, stages_error: true)}
  end

  ## Events

  @impl true
  def handle_event("draft", %{"draft" => draft}, socket) do
    identity = if socket.assigns.shipped.identity, do: draft["identity"] || ""

    methods =
      Map.merge(socket.assigns.draft["methods"], Map.get(draft, "methods", %{}))

    tuned_for = Map.get(draft, "tuned_for", socket.assigns.draft["tuned_for"]) |> blank()

    {:noreply,
     socket
     |> assign(draft: %{"identity" => identity, "methods" => methods, "tuned_for" => tuned_for})
     |> assign_lane()}
  end

  def handle_event("compare", %{"compare" => %{"version" => version}}, socket) do
    {:noreply, assign(socket, compare: parse_version(version))}
  end

  def handle_event("preview", %{"preview" => params}, socket) do
    call = String.to_existing_atom(params["call"])
    stage_id = blank(params["stage_id"])
    {:noreply, socket |> assign(stage_id: stage_id) |> preview(call, stage_id)}
  end

  def handle_event("publish", %{"publish" => %{"note" => note}}, socket) do
    %{subject: subject, draft: draft, current_user: operator} = socket.assigns

    attrs = %{
      subject: subject,
      identity: draft["identity"],
      methods: draft["methods"],
      tuned_for: draft["tuned_for"],
      note: blank(note)
    }

    case Engine.publish_prompt_version(attrs, actor: operator) do
      {:ok, version} ->
        {:noreply,
         socket
         |> put_flash(:info, "Published #{subject} version #{version.version}.")
         |> load()
         |> assign(compare: version.version)}

      {:error, error} ->
        {:noreply, put_flash(socket, :error, "Not published: #{Format.error(error)}")}
    end
  end

  defp parse_version(""), do: nil
  defp parse_version(version), do: String.to_integer(version)

  defp blank(nil), do: nil
  defp blank(text), do: if(String.trim(text) == "", do: nil, else: String.trim(text))

  defp preview(socket, call, stage_id) do
    %{subject: subject, role: role, draft: draft, current_user: operator} = socket.assigns

    with {:ok, selected} <- Preview.source(subject, draft),
         {:ok, context} <- stage_context(socket, stage_id, operator) do
      assign(socket,
        preview: Preview.render(role, call, selected, context),
        preview_error: nil
      )
    else
      {:error, reason} -> assign(socket, preview: nil, preview_error: describe(reason))
    end
  end

  defp stage_context(_socket, nil, _operator), do: {:ok, nil}

  defp stage_context(socket, stage_id, operator) do
    with {:ok, context} <- Preview.stage_context(stage_id, actor: operator) do
      if connected?(socket),
        do:
          Audit.record_read(
            operator,
            "/agents/prompts/#{socket.assigns.subject}",
            context.run.tenant_id
          )

      {:ok, context}
    end
  end

  defp describe(:not_readable), do: "That stage is not one you may read."
  defp describe(:no_role), do: "That stage's role has no prompt to preview."
  defp describe(reason) when is_binary(reason), do: "The draft does not render: #{reason}"
  defp describe(reason), do: inspect(reason)

  ## Rendering

  defp diffs(draft, against) when is_map(against) do
    fields =
      [{"identity", draft["identity"] || "", against.identity || ""}] ++
        for {call, text} <- Enum.sort(draft["methods"]),
            do: {call, text, Map.get(stringify(against.methods), call, "")}

    for {field, now, before} <- fields, now != before, do: {field, Preview.diff(before, now)}
  end

  defp diffs(_draft, nil), do: []

  defp compared(versions, version), do: Enum.find(versions, &(&1.version == version))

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
      <div id="prompt" class="space-y-6" data-subject={@subject}>
        <.link navigate={~p"/agents"} class="link link-hover text-sm text-base-content/70">
          <.icon name="hero-arrow-left" class="size-4" /> Engine
        </.link>

        <.page_header title={"Prompt: #{@subject}"}>
          <p :if={!@writer?} id="read-only" class="text-sm text-base-content/70">
            Read only: publishing a prompt needs the agent-configuration permission.
          </p>
        </.page_header>

        <.lane_sent :if={@lane || @lane_error} lane={@lane} error={@lane_error} subject={@subject} />

        <.card id="versions" title="Versions">
          <p class="text-sm text-base-content/70">
            A version runs only where a profile layer names it; with none, the shipped text runs.
          </p>
          <table class="table table-sm">
            <thead>
              <tr>
                <th>Version</th><th>Note</th><th>Author</th><th>Published</th><th>Named by</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={version <- @versions} data-version={version.version}>
                <td>v{version.version}</td>
                <td>{version.note}</td>
                <td>{Map.get(@authors, version.author_id, "the platform")}</td>
                <td>{Format.datetime(version.inserted_at)}</td>
                <td>
                  <span
                    :for={scope <- Map.get(@used_by, version.version, [])}
                    class="badge badge-ghost mr-1"
                    data-named-by={scope}
                  >
                    {scope}
                  </span>
                  <span :if={!Map.has_key?(@used_by, version.version)} class="text-base-content/60">
                    no layer
                  </span>
                </td>
              </tr>
              <tr :if={@versions == []} id="no-versions">
                <td colspan="5" class="text-base-content/60">
                  No version: {@subject} runs its shipped text.
                </td>
              </tr>
            </tbody>
          </table>
        </.card>

        <.card id="draft" title="Draft">
          <p class="text-sm text-base-content/70">
            A draft changes layers 1 to 3 only. The task, inputs, runtime sections, reply contract
            and the person's directives are filled in by the run and the platform.
          </p>
          <.form for={%{}} as={:draft} id="draft-form" phx-change="draft">
            <label :if={@shipped.identity} class="block space-y-1">
              <span class="font-medium">Identity (layer 2)</span>
              <textarea
                name="draft[identity]"
                rows="8"
                class="textarea textarea-bordered w-full font-mono text-xs"
              >{@draft["identity"]}</textarea>
            </label>
            <label :for={{call, text} <- Enum.sort(@draft["methods"])} class="block space-y-1">
              <span class="font-medium">Method: {call} (layer 3)</span>
              <textarea
                name={"draft[methods][#{call}]"}
                rows="12"
                class="textarea textarea-bordered w-full font-mono text-xs"
              >{text}</textarea>
            </label>
            <label class="block space-y-1">
              <span class="font-medium">Tuned for tier</span>
              <select name="draft[tuned_for]" class="select select-bordered select-sm">
                <option value="">no tier named</option>
                <option
                  :for={tier <- Lagrange.ModelAccess.Catalog.tiers()}
                  value={tier}
                  selected={to_string(tier) == @draft["tuned_for"]}
                >
                  {tier}
                </option>
              </select>
            </label>
          </.form>

          <.form
            :if={@writer?}
            phx-auto-recover="ignore"
            for={%{}}
            as={:publish}
            id="publish-form"
            phx-submit="publish"
            class="flex flex-wrap items-end gap-2"
          >
            <label class="grow">
              <span class="text-sm">Note (required)</span>
              <input type="text" name="publish[note]" class="input input-bordered w-full" />
            </label>
            <.button>Publish this draft</.button>
          </.form>
        </.card>

        <.card id="diffs" title="Differences" body_class="space-y-3">
          <.form for={%{}} as={:compare} id="compare-form" phx-change="compare">
            <label class="text-sm">
              Compare the draft with
              <select name="compare[version]" class="select select-sm select-bordered">
                <option value="">no published version</option>
                <option
                  :for={version <- @versions}
                  value={version.version}
                  selected={version.version == @compare}
                >
                  v{version.version}
                </option>
              </select>
            </label>
          </.form>
          <.diff id="diff-shipped" title="Against the shipped text" diffs={diffs(@draft, @shipped)} />
          <.diff
            :if={@compare}
            id="diff-version"
            title={"Against v#{@compare}"}
            diffs={diffs(@draft, compared(@versions, @compare))}
          />
        </.card>

        <.card :if={@role} id="preview-section" title="Preview" body_class="space-y-3">
          <.form
            for={%{}}
            as={:preview}
            id="preview-form"
            phx-submit="preview"
            class="flex flex-wrap items-end gap-2"
          >
            <label>
              <span class="text-sm">Call</span>
              <select name="preview[call]" class="select select-bordered">
                <option :for={call <- Enum.sort(Map.keys(@draft["methods"]))} value={call}>
                  {call}
                </option>
              </select>
            </label>
            <label class="grow">
              <span class="text-sm">Against a recorded stage</span>
              <select name="preview[stage_id]" class="select select-bordered w-full">
                <option value="">none: name each slot</option>
                <option
                  :for={stage <- @stages}
                  value={stage.id}
                  selected={stage.id == @stage_id}
                >
                  {Format.datetime(stage.inserted_at)} · run {String.slice(stage.run_id, 0, 8)} · attempt {stage.attempt}
                </option>
              </select>
            </label>
            <.button>Preview</.button>
          </.form>

          <p :if={@stages_error} id="stages-error" class="text-sm text-warning">
            The recent stages could not be read; preview names each slot.
          </p>
          <p :if={@preview_error} id="preview-error" class="text-error">{@preview_error}</p>

          <div :if={@preview} id="preview" class="space-y-3">
            <p :if={@preview.tier_warning} id="tier-warning" class="alert alert-warning text-sm">
              This draft was {@preview.tier_warning}. It still publishes; check it on that tier.
            </p>
            <p class="text-sm text-base-content/70">
              About {@preview.tokens} tokens in all, estimated at four characters to a token.
            </p>
            <article
              :for={{layer, n} <- Enum.with_index(@preview.layers, 1)}
              data-layer={layer.name}
              data-owner={layer.owner}
              data-locked={layer.locked?}
              class="rounded border border-base-300 p-3"
            >
              <header class="flex flex-wrap items-baseline gap-2 text-sm">
                <span class="font-semibold">{n}. {layer.name}</span>
                <span class="badge badge-ghost">{layer.owner}</span>
                <span :if={layer.locked?} class="badge badge-outline">locked</span>
                <span class="grow"></span>
                <span data-tokens={layer.tokens}>~{layer.tokens} tokens</span>
              </header>
              <pre class="mt-2 whitespace-pre-wrap text-xs">{layer.text}</pre>
            </article>
          </div>
        </.card>
      </div>
    </Layouts.admin>
    """
  end

  attr(:lane, :map, required: true)
  attr(:error, :string, default: nil)
  attr(:subject, :string, required: true)

  defp lane_sent(assigns) do
    ~H"""
    <.card id="lane-sent" title="What a lane of this method is sent" body_class="space-y-3">
      <p :if={@error} id="lane-error" class="text-error">{@error}</p>
      <div :if={@lane} class="space-y-3">
        <p class="text-sm text-base-content/70">
          About {@lane.tokens} tokens for a design pass, estimated at four characters to a token,
          as the draft below would send it. The run's own values show in parentheses.
        </p>
        <.lane_parts id="lane-system" title="System prompt" parts={@lane.system} subject={@subject} />
        <.lane_parts
          id="lane-design"
          title="Design pass: one message, these parts in order"
          parts={@lane.design}
          subject={@subject}
        />
        <.lane_parts
          :if={@lane.research != []}
          id="lane-research"
          title="Research rounds: run before the design pass"
          parts={@lane.research}
          subject={@subject}
        />
        <details id="lane-workspace" class="rounded border border-base-300 p-3">
          <summary class="cursor-pointer text-sm font-semibold">
            Workspace files the lane reads when it needs them ({length(@lane.workspace)})
          </summary>
          <ul class="mt-2 space-y-1 text-sm">
            <li :for={file <- @lane.workspace} data-file={file.name}>
              <details :if={file.text}>
                <summary class="cursor-pointer font-mono text-xs">
                  {file.name} <span class="text-base-content/60">{file.bytes} bytes</span>
                </summary>
                <pre class="mt-1 max-h-96 overflow-auto whitespace-pre-wrap text-xs">{file.text}</pre>
              </details>
              <span :if={!file.text} class="font-mono text-xs">
                {file.name} <span class="text-base-content/60">written by the run</span>
              </span>
            </li>
          </ul>
        </details>
      </div>
    </.card>
    """
  end

  attr(:id, :string, required: true)
  attr(:title, :string, required: true)
  attr(:parts, :list, required: true)
  attr(:subject, :string, required: true)

  defp lane_parts(assigns) do
    ~H"""
    <div id={@id} class="space-y-2">
      <h3 class="font-medium">{@title}</h3>
      <details
        :for={part <- @parts}
        data-part={part.name}
        data-owner={part.owner}
        open={part.edit == @subject}
        class="rounded border border-base-300 p-3"
      >
        <summary class="flex cursor-pointer flex-wrap items-baseline gap-2 text-sm">
          <span class="font-semibold">{part.label}</span>
          <span class="badge badge-ghost badge-sm">{part.owner}</span>
          <span :if={part.edit == @subject} class="badge badge-primary badge-sm">edited below</span>
          <.link
            :if={part.edit && part.edit != @subject}
            navigate={~p"/agents/prompts/#{part.edit}"}
            class="link text-xs"
            data-edit={part.edit}
          >
            edit {part.edit}
          </.link>
          <span :if={!part.edit} class="text-xs text-base-content/60">no version changes it</span>
          <span class="grow"></span>
          <span data-tokens={part.tokens} class="text-xs">~{part.tokens} tokens</span>
        </summary>
        <pre class="mt-2 max-h-[32rem] overflow-auto whitespace-pre-wrap text-xs">{part.text}</pre>
      </details>
    </div>
    """
  end

  attr(:id, :string, required: true)
  attr(:title, :string, required: true)
  attr(:diffs, :list, required: true)

  defp diff(assigns) do
    ~H"""
    <div id={@id} class="space-y-2">
      <h3 class="font-medium">{@title}</h3>
      <p :if={@diffs == []} class="text-sm text-base-content/60">No difference.</p>
      <div :for={{field, lines} <- @diffs} data-field={field}>
        <p class="text-sm font-medium">{field}</p>
        <pre class="whitespace-pre-wrap text-xs"><span
            :for={{op, line} <- lines}
            :if={op != :eq}
            data-op={op}
            class={if op == :ins, do: "block text-success", else: "block text-error line-through"}
          >{if op == :ins, do: "+ ", else: "- "}{line}</span></pre>
      </div>
    </div>
    """
  end
end
