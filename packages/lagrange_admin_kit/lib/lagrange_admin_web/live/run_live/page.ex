defmodule LagrangeAdminWeb.RunLive.Page do
  @moduledoc """
  `/runs/:id`: one run end to end, read-only: outcome, stages, walls, gates,
  tokens and cost per model, browser errors, events, and where its designs
  stand.

  The stages and walls come from the run's report (`agents/FR-263`), which
  a product's run section supplies.
  Each stage is one panel (`admin-console/FR-032`): what it ran with (its manifest, with the digest a
  link to every run sharing it), what it spent (its account and its tool
  calls by tool), and its walls. Later changes add to these panels rather
  than lay the page out again.

  Each call's "explain" (`admin-console/FR-024/S2`) sets what the stage ran
  with and where each value came from, read from its manifest, beside what
  the same subject resolves to now for this run's tenant at the stage's
  attempt, through the resolver a launch calls.

  Stages are ordered by `started_at`, never by insertion: a resumed stage is
  inserted late, and the timeline must read the way the run went. Events are
  read 200 at a time by `seq`, gapless per run, into a stream. Opening the
  page records the operator's read of the run's tenant, once an hour.

  Each section the product declares (`LagrangeAdminWeb.RunSection`,
  `admin-console/FR-059`) is loaded and drawn in its own boundary: one that
  raises is logged and shows a one-line notice, and the rest of the page
  draws. A section's `:report` is the report the stage and wall panels read.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  require Ash.Query
  require Logger

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.ClientError
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.TerminalCause
  alias Lagrange.Operators.Audit
  alias LagrangeAdminWeb.AgentsLive.Provenance
  alias LagrangeAdminWeb.Format
  alias LagrangeAdminWeb.Links
  alias LagrangeAdminWeb.ProductAdmin.Info
  alias LagrangeAdminWeb.RunSection
  alias LagrangeAdminWeb.ThreadLive

  @events 200
  @errors 50

  # The fields "explain" shows: the manifest's key, and the profile field
  # whose provenance it records (an effort comes from the ladder).
  @explained [
    {"tier", "tier"},
    {"effort", "ladder"},
    {"max_turns", "max_turns"},
    {"tools", "tools"}
  ]

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    operator = socket.assigns.current_user

    case Ash.get(Run, id, actor: operator, load: [:thread, :kind]) do
      {:ok, run} ->
        if connected?(socket), do: Audit.record_read(operator, "/runs/#{run.id}", run.tenant_id)

        {:ok,
         socket
         |> assign(
           page_title: "Run #{Links.short(run.id)}",
           live_resource: ThreadLive,
           run: run,
           facts: Lagrange.Engine.run_facts(run, actor: operator),
           arm: arm(run, operator),
           gates: read(gates(run), operator),
           client_errors: read(client_errors(run), operator),
           loaded?: false,
           load_error: false,
           report: report([]),
           now: %{},
           tier_warnings: %{},
           sections: [],
           consumption: [],
           artifacts: [],
           reused: %{},
           compare_ids: nil,
           compare: nil
         )
         |> stream_configure(:events, dom_id: &"event-#{&1.seq}")
         |> events_after(nil)
         |> load_page()}

      {:error, _not_found} ->
        {:ok,
         socket
         |> put_flash(:error, "That run does not exist.")
         |> push_navigate(to: ~p"/threads")}
    end
  end

  defp load_page(socket) do
    %{run: run, current_user: operator} = socket.assigns

    if connected?(socket),
      do: start_async(socket, :page, fn -> page(run, operator) end),
      else: socket
  end

  defp page(run, operator) do
    sections = sections(run, operator)
    report = report(sections)
    now = resolved_now(run, report)

    %{
      sections: sections,
      report: report,
      now: now,
      tier_warnings: tier_warnings(now),
      consumption: Lagrange.Metering.run_totals_by_model(to_string(run.id)),
      artifacts: artifacts(run, operator),
      reused: reused(run, operator)
    }
  end

  @impl true
  def handle_async(:page, {:ok, page}, socket) do
    socket = socket |> assign(page) |> assign(loaded?: true)
    {:noreply, assign(socket, :compare, compare_of(socket.assigns))}
  end

  def handle_async(:page, {:exit, reason}, socket) do
    Logger.warning("run page read failed: #{inspect(reason)}")
    {:noreply, assign(socket, load_error: true)}
  end

  # The report's first page of events is not shown: the page streams its
  # own, page by page, below.
  defp escalations(%Run{route_facts: %{"escalations" => [_ | _] = entries}}), do: entries
  defp escalations(_run), do: []

  defp escalation_line(%{"suppressed" => true} = entry),
    do: "Would have planned first: #{entry["words"]} (planner off by #{entry["source"]})"

  defp escalation_line(entry), do: "Planned first: #{entry["words"]}"

  defp arm(%Run{experiment_arm_id: nil}, _operator), do: nil

  defp arm(%Run{experiment_arm_id: id}, operator) do
    case Ash.get(Lagrange.Engine.Evals.ExperimentArm, id, actor: operator, load: [:experiment]) do
      {:ok, arm} -> arm
      {:error, _gone} -> %{id: id, key: Links.short(id), experiment: nil}
    end
  end

  @deciders %{person: "the person", rule: "a rule", reader: "the reader"}

  @reasons %{
    size_tweak: "the reader sized it a tweak",
    size_change: "the reader sized it a change",
    size_feature: "the reader sized it a feature",
    size_timeout: "the sizing took too long, so the default route",
    reader_failed: "the reader could not size it, so the default route",
    design_reading: "the design reading named a page change",
    person: "the person chose it",
    backfill: "recorded before routes, from its starting stage"
  }

  defp route_line(run, arm) do
    [
      "Route #{run.route}",
      "decided by #{Map.get(@deciders, run.route_decided_by, to_string(run.route_decided_by))}",
      Map.get(@reasons, run.route_reason, to_string(run.route_reason)),
      if(arm, do: "arm #{arm.key}#{experiment_key(arm)}", else: "no arm"),
      if(run.origin == :replay, do: "replay")
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" · ")
  end

  defp experiment_key(%{experiment: %{key: key}}), do: " of #{key}"
  defp experiment_key(_arm), do: ""

  defp sections(run, operator) do
    for section <- Info.run_sections(Info.configured()),
        drawn = RunSection.draw(section, run, operator),
        do: drawn
  end

  defp report(sections),
    do: Enum.find_value(sections, & &1.report) || %{"stages" => [], "walls" => []}

  defp recorded?(%{"run" => %{"executor_mode" => "replay"}}), do: true
  defp recorded?(_report), do: false

  # What each recorded call's subject resolves to now, for this run's tenant
  # at its stage's attempt: one registry read, then a pure resolve per call.
  defp resolved_now(run, report) do
    entries =
      for stage <- report["stages"],
          {call, %{"subject" => subject}} <- stage["manifest"] || %{},
          is_binary(subject),
          do: {stage, call, subject}

    if entries == [] do
      %{}
    else
      context = Loader.context(run, nil)

      Map.new(entries, fn {stage, call, subject} ->
        at_attempt = %{context | attempt: stage["attempt"] || 1}
        {{stage["id"], call}, Profiles.resolve(subject, at_attempt)}
      end)
    end
  end

  defp tier_warnings(now) do
    Map.new(now, fn {key, resolved} ->
      {key, Lagrange.Engine.Prompt.resolved_tier_warning(resolved.subject, resolved)}
    end)
  end

  defp gates(run) do
    Gate
    |> Ash.Query.filter(run_id == ^run.id)
    |> Ash.Query.sort(inserted_at: :asc)
  end

  # One page of events after `seq` (exclusive), into the stream. The cursor
  # is the last `seq` read when a full page came back, else `nil`.
  defp events_after(socket, after_seq) do
    %{run: run, current_user: operator} = socket.assigns

    rows =
      RunEvent
      |> Ash.Query.filter(run_id == ^run.id)
      |> then(&if(after_seq, do: Ash.Query.filter(&1, seq > ^after_seq), else: &1))
      |> Ash.Query.sort(seq: :asc)
      |> Ash.Query.limit(@events)
      |> read(operator)

    socket
    |> assign(:events_next, if(length(rows) == @events, do: List.last(rows).seq))
    |> assign(:events_empty?, is_nil(after_seq) and rows == [])
    |> stream(:events, rows)
  end

  defp client_errors(run) do
    ClientError
    |> Ash.Query.filter(run_id == ^run.id)
    |> Ash.Query.sort(last_seen_at: :desc)
    |> Ash.Query.limit(@errors)
  end

  # One run's rows: a handful of stages and gates, a page of events.
  defp read(query, operator) do
    case Ash.read(query, actor: operator) do
      {:ok, rows} -> rows
      {:error, _error} -> []
    end
  end

  defp artifacts(run, operator) do
    case Lagrange.Engine.list_run_artifacts(run.id, actor: operator) do
      {:ok, rows} -> Enum.map(rows, &artifact_row(&1, run))
      {:error, _error} -> []
    end
  end

  defp reused(run, operator) do
    stages =
      Lagrange.Engine.Stage
      |> Ash.Query.filter(run_id == ^run.id and not is_nil(reused_from_stage_id))
      |> read(operator)

    sources =
      Lagrange.Engine.Stage
      |> Ash.Query.filter(id in ^Enum.map(stages, & &1.reused_from_stage_id))
      |> read(operator)
      |> Map.new(&{&1.id, &1.run_id})

    accounts = reused_accounts(stages, operator)

    Map.new(stages, fn stage ->
      {stage.id,
       %{
         source_run_id: Map.get(sources, stage.reused_from_stage_id),
         cost: get_in(accounts, [stage.id, :cost_usd]) || 0
       }}
    end)
  end

  defp reused_accounts([], _operator), do: %{}

  defp reused_accounts(stages, operator),
    do: Lagrange.Engine.Invocations.account(Enum.map(stages, & &1.id), actor: operator)

  defp artifact_row(artifact, run) do
    {preview, error} =
      case Lagrange.Engine.Artifacts.held(artifact) do
        :ok -> {safe_preview(artifact, run), nil}
        {:error, reason} -> {nil, reason}
      end

    %{
      artifact: artifact,
      id: artifact.id,
      stage_id: artifact.stage_id,
      type: artifact.type,
      label: Lagrange.Engine.Artifacts.label(artifact.type, run),
      preview: preview,
      error: error,
      digest: artifact.digest,
      byte_size: artifact.byte_size
    }
  end

  defp safe_preview(artifact, run) do
    Lagrange.Engine.Artifacts.preview(artifact, run)
  rescue
    _error -> nil
  end

  defp artifact_groups(rows) do
    rows
    |> Enum.group_by(& &1.stage_id)
    |> Enum.sort_by(fn {_stage_id, [first | _]} -> first.id end)
  end

  defp compare(rows, run, ids) do
    with [left_id, right_id] <- String.split(ids, ",", parts: 2),
         %{artifact: left} <- Enum.find(rows, &(&1.id == left_id)),
         %{artifact: right} <- Enum.find(rows, &(&1.id == right_id)),
         true <- left.type == right.type do
      %{
        label: Lagrange.Engine.Artifacts.label(left.type, run),
        left: left.id,
        right: right.id,
        lines: Lagrange.Engine.Artifacts.diff(left, right, run)
      }
    else
      _none -> nil
    end
  rescue
    _error -> nil
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket = assign(socket, :compare_ids, params["compare"])
    {:noreply, assign(socket, :compare, compare_of(socket.assigns))}
  end

  defp compare_of(%{compare_ids: ids, artifacts: rows, run: run}) when is_binary(ids),
    do: compare(rows, run, ids)

  defp compare_of(_assigns), do: nil

  @impl true
  def handle_event("more-events", _params, %{assigns: %{events_next: nil}} = socket),
    do: {:noreply, socket}

  def handle_event("more-events", _params, socket),
    do: {:noreply, events_after(socket, socket.assigns.events_next)}

  def handle_event("forget", %{"id" => id}, socket) do
    %{run: run, artifacts: rows, current_user: operator} = socket.assigns

    case Enum.find(rows, &(&1.id == id)) do
      %{artifact: artifact} -> Lagrange.Engine.forget_artifact(artifact, actor: operator)
      nil -> nil
    end

    {:noreply, assign(socket, artifacts: artifacts(run, operator), reused: reused(run, operator))}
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
      step_up={assigns[:step_up]}
    >
      <div id="run" class="space-y-6">
        <.link
          navigate={~p"/threads/#{@run.thread_id}"}
          class="link link-hover text-sm text-base-content/70"
        >
          <.icon name="hero-arrow-left" class="size-4" /> {(@run.thread && @run.thread.title) ||
            "Thread"}
        </.link>

        <.page_header title={"Run #{Links.short(@run.id)}"} class="space-y-1">
          <div class="flex flex-wrap items-center gap-2 text-sm text-base-content/70">
            <.status_badge id="run-outcome" state={@run.state}>
              {@run.state}{cause(@run.terminal_cause)}
            </.status_badge>
            <span>{@run.kind}</span>
            <span :if={@facts.render}>Render: {@facts.render}</span>
            <span :if={@facts.items != []}>Items: {Enum.join(@facts.items, ", ")}</span>
            <span :if={@run.failed_stage}>Failed at: {@run.failed_stage}</span>
            <span>Tenant: <Links.tenant item={@run} /></span>
            <span>Started {Format.precise(@run.started_at || @run.inserted_at)}</span>
            <span :if={@run.terminated_at}>Ended {Format.precise(@run.terminated_at)}</span>
          </div>
          <p :if={@run.route} id="run-route" class="text-sm" data-route={@run.route}>
            {route_line(@run, @arm)}
          </p>
        </.page_header>

        <div :if={@load_error} id="run-load-error" role="alert" class="alert alert-warning">
          This run's report could not be read. Reload the page to try again.
        </div>
        <p :if={not @loaded? and not @load_error} id="run-loading" class="text-sm">
          Reading the run's report…
        </p>

        <div :if={@loaded?} class="space-y-6">
          <div
            :for={section <- @sections}
            :if={section.html || section.failed?}
            id={"run-section-#{section.name}"}
            class="space-y-6"
          >
            <p :if={section.failed?} data-section-failed class="text-sm text-error">
              The {section.name} section could not be drawn; the error is in the log.
            </p>
            {section.html}
          </div>

          <.card :if={escalations(@run) != []} id="run-escalations" title="Escalations">
            <p
              :for={entry <- escalations(@run)}
              data-escalation={entry["stage_id"]}
              data-suppressed={to_string(entry["suppressed"] == true)}
              class="text-sm"
            >
              {escalation_line(entry)}
            </p>
          </.card>

          <.card title="Artifacts">
            <p :if={@artifacts == []} class="text-base-content/60">No artifact recorded.</p>
            <div id="artifacts" class="space-y-3">
              <section
                :for={{stage_id, rows} <- artifact_groups(@artifacts)}
                data-stage={stage_id || "admission"}
                class="space-y-1"
              >
                <h3 class="text-sm font-semibold">
                  {if stage_id, do: stage_name(@report["stages"], stage_id), else: "Admission"}
                </h3>
                <p
                  :for={reuse <- List.wrap(@reused[stage_id])}
                  data-reused
                  data-cost={to_string(reuse.cost)}
                  class="text-sm text-base-content/70"
                >
                  Reused from
                  <.link
                    :if={reuse.source_run_id}
                    navigate={~p"/runs/#{reuse.source_run_id}"}
                    class="link"
                  >
                    run {Links.short(reuse.source_run_id)}
                  </.link>
                  · {Format.usd(reuse.cost)}
                </p>
                <div
                  :for={row <- rows}
                  id={"artifact-#{row.id}"}
                  data-artifact={row.id}
                  data-artifact-type={row.type}
                  class="flex flex-wrap items-baseline gap-2 text-sm"
                >
                  <span class="font-medium">{row.label}</span>
                  <span :if={row.preview && !row.error}>{row.preview}</span>
                  <span :if={row.error} class="text-error">could not be read</span>
                  <span :if={is_nil(row.preview) || row.error} class="font-mono text-base-content/70">
                    {row.digest}<span :if={row.byte_size}> · {row.byte_size} bytes</span>
                  </span>
                  <button
                    :if={row.artifact.key && is_nil(row.artifact.forgotten_at)}
                    type="button"
                    phx-click="forget"
                    phx-value-id={row.id}
                    data-forget
                    class="btn btn-ghost btn-xs"
                  >
                    Forget
                  </button>
                </div>
              </section>
            </div>
            <div :if={@compare} data-artifact-diff class="mt-4 space-y-1">
              <h3 class="text-sm font-semibold">{@compare.label}: compared</h3>
              <pre class="text-xs"><div
                :for={{kind, line} <- @compare.lines}
                data-line={kind}
                class={[
                  kind == :added && "text-success",
                  kind == :removed && "text-error"
                ]}
              >{line}</div></pre>
            </div>
          </.card>

          <.card title="Stages">
            <p :if={@report["stages"] == []} class="text-base-content/60">No stage started.</p>
            <div id="stages" class="space-y-4">
              <article
                :for={stage <- @report["stages"]}
                id={"stage-#{stage["id"]}"}
                data-role={stage["role"]}
                class="rounded-box border border-base-300 p-4 space-y-3"
              >
                <header class="flex flex-wrap items-baseline gap-3">
                  <h3 class="font-semibold">{stage["role"]} · attempt {stage["attempt"]}</h3>
                  <span class="text-sm">{outcome(stage["outcome"])}</span>
                  <span :if={@reused[stage["id"]]} class="badge badge-sm" data-reused>Reused</span>
                  <span class="text-sm text-base-content/70">
                    {Format.precise(at(stage["started_at"]))} · took {took(
                      at(stage["started_at"]),
                      at(stage["finished_at"])
                    )}
                  </span>
                  <span :if={stage["self_check"]} class="text-sm text-base-content/70">
                    Self-check: {stage["self_check"]}
                  </span>
                  <.link
                    :if={stage["role"] in ~w(briefer planner coder verifier)}
                    navigate={~p"/runs/#{@run.id}/stages/#{stage["id"]}/context"}
                    class="link text-sm"
                    data-context
                  >
                    What the model saw
                  </.link>
                </header>

                <div :if={stage["walls"] != []} class="flex flex-wrap gap-2" data-stage-walls>
                  <span :for={code <- stage["walls"]} class="badge badge-warning" data-wall={code}>
                    {code}
                  </span>
                </div>

                <div data-manifest>
                  <p :if={stage["manifest"] in [nil, %{}]} class="text-sm text-base-content/60">
                    No manifest recorded.
                  </p>
                  <p :if={stage["manifest_digest"]} class="text-sm">
                    Configuration
                    <.link
                      navigate={~p"/runs?#{%{digest: stage["manifest_digest"]}}"}
                      class="link font-mono"
                      data-digest={stage["manifest_digest"]}
                    >
                      {String.slice(stage["manifest_digest"], 0, 12)}
                    </.link>
                  </p>
                  <table :if={stage["manifest"] not in [nil, %{}]} class="table table-xs">
                    <thead>
                      <tr>
                        <th>Call</th><th>Model</th><th>Reported</th><th>Effort</th><th>Tools</th><th>
                          Instructions
                        </th><th>Harness</th><th>Explain: ran with · resolves to now</th>
                      </tr>
                    </thead>
                    <tbody>
                      <tr :for={{call, entry} <- calls(stage["manifest"])} data-call={call}>
                        <td>{call}</td>
                        <td data-field="model">{entry["model"] || "—"}</td>
                        <td>{entry["reported_model"] || "—"}</td>
                        <td data-field="effort">{entry["effort"] || "—"}</td>
                        <td data-field="tools">{tools(entry["tools"])}</td>
                        <td data-field="instruction_digest" class="font-mono">
                          {short_digest(entry["instruction_digest"])}
                        </td>
                        <td data-field="harness_version">{entry["harness_version"] || "—"}</td>
                        <td data-field="explain">
                          <span :if={!entry["subject"]}>—</span>
                          <dl :if={entry["subject"]} class="space-y-1 text-xs">
                            <div :for={{field, source} <- explained()} data-explain={field}>
                              <dt class="inline font-semibold">{field}:</dt>
                              <dd class="inline" data-ran>
                                {Provenance.value(entry[field])} · {ran_source(entry, source)}
                              </dd>
                              <dd class="text-base-content/70" data-now>
                                now {now_value(@now[{stage["id"], call}], field)} · {now_source(
                                  @now[{stage["id"], call}],
                                  source
                                )}
                              </dd>
                            </div>
                            <div
                              :if={@tier_warnings[{stage["id"], call}]}
                              data-tier-warning
                              class="text-warning"
                            >
                              now prompt {@tier_warnings[{stage["id"], call}]}
                            </div>
                          </dl>
                        </td>
                      </tr>
                    </tbody>
                  </table>
                </div>

                <dl class="grid grid-cols-2 gap-x-4 gap-y-1 text-sm sm:grid-cols-4" data-account>
                  <dt class="text-base-content/60">Tokens in / out</dt>
                  <dd>
                    {count(stage["account"]["input_tokens"])} / {count(
                      stage["account"]["output_tokens"]
                    )}
                  </dd>
                  <dt class="text-base-content/60">Cache read / write</dt>
                  <dd>
                    {count(stage["account"]["cache_read_tokens"])} / {count(
                      stage["account"]["cache_write_tokens"]
                    )}
                  </dd>
                  <dt class="text-base-content/60">
                    {if recorded?(@report), do: "Cost (recorded)", else: "Cost"}
                  </dt>
                  <dd data-cost-basis={if recorded?(@report), do: "recorded", else: "spent"}>
                    {Format.usd(stage["account"]["cost_usd"])}
                  </dd>
                  <dt class="text-base-content/60">Turns</dt>
                  <dd>{count(stage["account"]["turns"])}</dd>
                  <dt class="text-base-content/60">API time</dt>
                  <dd>{ms(stage["account"]["duration_ms"])}</dd>
                  <dt class="text-base-content/60">Tool calls</dt>
                  <dd>{count(stage["account"]["tool_calls"])}{unreported(stage["account"])}</dd>
                </dl>

                <p :if={stage["tools"] != []} class="text-sm" data-tools>
                  <span
                    :for={tool <- stage["tools"]}
                    class="mr-3"
                    data-tool={tool["name"]}
                  >{tool["name"]} × {tool["calls"]}</span>
                </p>
              </article>
            </div>
          </.card>

          <.card id="walls" title="Walls">
            <p :if={@report["walls"] == []} class="text-base-content/60">None hit.</p>
            <ol :if={@report["walls"] != []} class="space-y-1 text-sm">
              <li
                :for={wall <- @report["walls"]}
                id={"wall-#{wall["id"]}"}
                data-wall={wall["code"]}
                class="flex flex-wrap gap-3"
              >
                <span class="w-40 text-base-content/60">
                  {Format.precise(at(wall["detected_at"]))}
                </span>
                <span class="font-medium">{wall["code"]}</span>
                <.link :if={wall["stage_id"]} href={"#stage-#{wall["stage_id"]}"} class="link">
                  {stage_name(@report["stages"], wall["stage_id"])}
                </.link>
                <span :if={is_nil(wall["stage_id"])} class="text-base-content/60">the run</span>
                <.link :if={wall_seq(wall)} href={"#event-#{wall_seq(wall)}"} class="link">
                  event {wall_seq(wall)}
                </.link>
              </li>
            </ol>
          </.card>

          <.card :if={@gates != []} id="gates" title="Gates">
            <.table
              id="gates-rows"
              rows={@gates}
              class="table table-sm"
              row_attrs={fn gate -> %{"id" => "gate-#{gate.id}"} end}
            >
              <:col :let={gate} label="Kind">{gate.kind}</:col>
              <:col :let={gate} label="Opened">{Format.precise(gate.inserted_at)}</:col>
              <:col :let={gate} label="Decided">{Format.precise(gate.decided_at) || "—"}</:col>
              <:col :let={gate} label="Expires">{Format.precise(gate.expires_at) || "—"}</:col>
            </.table>
          </.card>

          <.card id="consumption" title="Consumption">
            <p :if={@consumption == []} class="text-base-content/60">Nothing metered.</p>
            <.table
              :if={@consumption != []}
              id="consumption-rows"
              rows={@consumption}
              class="table table-sm"
              row_attrs={fn row -> %{"data-model" => row.model} end}
            >
              <:col :let={row} label="Model">{row.model || "unknown"}</:col>
              <:col :let={row} label="Tokens">{decimal(row.tokens, 0)}</:col>
              <:col :let={row} label="Cost">{decimal(row.cost, 2)}</:col>
            </.table>
          </.card>
        </div>

        <.card id="client-errors" title="Browser errors">
          <p :if={@client_errors == []} class="text-base-content/60">None recorded.</p>
          <.table
            :if={@client_errors != []}
            id="client-errors-rows"
            rows={@client_errors}
            class="table table-sm"
            row_attrs={fn error -> %{"id" => "client-error-#{error.id}"} end}
          >
            <:col :let={error} label="Last seen">{Format.datetime(error.last_seen_at)}</:col>
            <:col :let={error} label="Source">{error.source}</:col>
            <:col :let={error} label="Message">
              <.link navigate={~p"/client-errors/#{error.id}/show"} class="link">
                {String.slice(error.message || "", 0, 160)}
              </.link>
            </:col>
            <:col :let={error} label="Reports">{error.count}</:col>
          </.table>
        </.card>

        <.card id="events" title="Events">
          <p :if={@events_empty?} class="text-base-content/60">No events.</p>
          <ol id="event-rows" phx-update="stream" class="space-y-1 text-sm">
            <li :for={{dom_id, event} <- @streams.events} id={dom_id} class="flex gap-3">
              <span class="text-base-content/60 w-8 text-right">{event.seq}</span>
              <span class="w-40 text-base-content/60">{Format.precise(event.occurred_at)}</span>
              <span class="font-medium">{event.kind}</span>
              <span class="truncate text-base-content/70">{summary(event.payload)}</span>
            </li>
          </ol>
          <div :if={@events_next} class="card-actions justify-center">
            <button
              id="more-events"
              type="button"
              class="btn btn-ghost btn-sm"
              phx-click="more-events"
            >
              Show more
            </button>
          </div>
        </.card>
      </div>
    </Layouts.admin>
    """
  end

  defp at(nil), do: nil

  defp at(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, at, _offset} -> at
      _unreadable -> nil
    end
  end

  # A manifest's calls in the order a stage makes them.
  @call_order %{"plan" => 0, "execute" => 1, "repair" => 2}
  defp calls(manifest),
    do: Enum.sort_by(manifest, fn {call, _} -> {Map.get(@call_order, call, 9), call} end)

  defp explained, do: @explained

  # The source the manifest recorded; a manifest from before provenance was
  # recorded says so rather than guess.
  defp ran_source(%{"provenance" => %{} = provenance}, source),
    do: Provenance.describe(provenance[source])

  defp ran_source(_entry, _source), do: "source not recorded"

  defp now_value(nil, _field), do: "—"
  defp now_value(resolved, field), do: Provenance.value(Profiles.values_json(resolved)[field])

  defp now_source(nil, _source), do: "—"

  defp now_source(resolved, source),
    do: Provenance.describe(resolved.provenance[String.to_existing_atom(source)])

  defp tools(nil), do: "—"
  defp tools(list) when is_list(list), do: Enum.join(list, ", ")
  defp tools(other), do: to_string(other)

  defp short_digest(nil), do: "—"
  defp short_digest(digest), do: String.slice(digest, 0, 12)

  defp count(nil), do: "—"
  defp count(n), do: to_string(n)

  defp ms(nil), do: "—"
  defp ms(ms), do: took_ms(ms)

  defp unreported(%{"unreported" => true}), do: " (unreported)"
  defp unreported(_account), do: ""

  defp stage_name(stages, id) do
    case Enum.find(stages, &(&1["id"] == id)) do
      nil -> "a stage"
      stage -> "#{stage["role"]} · attempt #{stage["attempt"]}"
    end
  end

  # The event that met a wall's condition, when the wall names one.
  defp wall_seq(%{"detail" => %{"seq" => seq}}) when is_integer(seq), do: seq
  defp wall_seq(_wall), do: nil

  defp cause(nil), do: ""
  defp cause(cause), do: " · " <> TerminalCause.label(cause)

  defp outcome(nil), do: "running"

  defp outcome(cause) when is_binary(cause),
    do: TerminalCause.label(String.to_existing_atom(cause))

  defp outcome(cause), do: TerminalCause.label(cause)

  defp took(%DateTime{} = from, %DateTime{} = to),
    do: took_ms(DateTime.diff(to, from, :millisecond))

  defp took(_from, _to), do: "—"

  defp took_ms(ms) when ms < 1000, do: "#{ms} ms"
  defp took_ms(ms), do: "#{Float.round(ms / 1000, 1)} s"

  defp summary(payload) when payload == %{} or is_nil(payload), do: ""

  defp summary(payload),
    do: payload |> inspect(limit: 6, printable_limit: 120) |> String.slice(0, 160)

  defp decimal(nil, _places), do: "—"
  defp decimal(value, places), do: value |> Decimal.round(places) |> Decimal.to_string(:normal)
end
