defmodule LagrangeAdminWeb.ReplayLive.Page do
  @moduledoc """
  `/agents/replays/:id`: one replay (`admin-console/FR-031`). It shows the
  estimate first; an operator granted `configures_agents?` starts the replay
  only by confirming it with a reason. The pairs appear as they run, side by
  side with each run's figures and links to both runs, and any operator
  records a preference per pair. The page totals the preferences and the
  figures per arm.

  The runs are the house tenant's, so a connected mount records the read.
  While the replay runs, the page rereads its pairs every few seconds.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  on_mount({LagrangeAdminWeb.AgentWriter, {:guard, only: ~w(start confirm)}})

  alias Lagrange.Engine
  alias Lagrange.Engine.Evals.Replays
  alias Lagrange.Engine.Evals.Replays.Results
  alias Lagrange.Operators.Audit
  alias LagrangeAdminWeb.Format

  @refresh_ms 5_000
  @choices %{"a" => :a, "b" => :b, "same" => :same, "both_bad" => :both_bad}
  @choice_labels [{"a", "A"}, {"b", "B"}, {"same", "Same"}, {"both_bad", "Both bad"}]

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    operator = socket.assigns.current_user

    case Engine.get_replay(id, actor: operator) do
      {:ok, replay} ->
        if connected?(socket),
          do:
            Audit.record_read(operator, "/agents/replays/#{id}", Replays.Items.house_tenant_id())

        {:ok,
         socket
         |> assign(
           page_title: "Replay",
           live_resource: nil,
           dialog: nil,
           choices: @choice_labels
         )
         |> load(replay)}

      {:error, _not_found} ->
        {:ok,
         socket
         |> put_flash(:error, "That replay does not exist.")
         |> push_navigate(to: ~p"/agents/replays")}
    end
  end

  defp load(socket, replay) do
    replay = Ash.load!(replay, [:experiment, :golden_set, :arm_a, :arm_b], authorize?: false)

    if connected?(socket) and replay.status == :running,
      do: Process.send_after(self(), :refresh, @refresh_ms)

    assign(socket, replay: replay, results: Results.for_replay(replay))
  end

  defp reload(socket) do
    load(socket, Engine.get_replay!(socket.assigns.replay.id, actor: socket.assigns.current_user))
  end

  @impl true
  def handle_info(:refresh, socket), do: {:noreply, reload(socket)}

  @impl true
  def handle_event("prefer", %{"pair" => pair_id, "choice" => choice}, socket)
      when is_map_key(@choices, choice) do
    operator = socket.assigns.current_user

    with %{pair: pair} <- Enum.find(socket.assigns.results.pairs, &(&1.pair.id == pair_id)),
         {:ok, _pair} <-
           Engine.prefer_replay_pair(pair, %{preference: @choices[choice]}, actor: operator) do
      {:noreply, reload(socket)}
    else
      nil -> {:noreply, put_flash(socket, :error, "That pair is not this replay's.")}
      {:error, error} -> {:noreply, put_flash(socket, :error, Format.error(error))}
    end
  end

  def handle_event("start", _params, socket),
    do: {:noreply, assign(socket, dialog: %{error: nil})}

  def handle_event("confirm", %{"reason" => reason}, %{assigns: %{dialog: %{} = dialog}} = socket) do
    operator = socket.assigns.current_user

    case Engine.start_replay(socket.assigns.replay, %{reason: reason}, actor: operator) do
      {:ok, replay} ->
        {:noreply,
         socket
         |> assign(dialog: nil)
         |> load(replay)
         |> put_flash(:info, "Started: #{Replays.describe(replay.estimate)}.")}

      {:error, error} ->
        {:noreply, assign(socket, dialog: %{dialog | error: Format.error(error)})}
    end
  end

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, dialog: nil)}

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
      <div id="replay" class="space-y-6">
        <.link navigate={~p"/agents/replays"} class="link link-hover text-sm text-base-content/70">
          <.icon name="hero-arrow-left" class="size-4" /> Replays
        </.link>

        <header class="space-y-1">
          <h1 class="text-2xl font-semibold">
            Replay of
            <.link navigate={~p"/agents/experiments/#{@replay.experiment_id}"} class="link">
              {@replay.experiment.key}
            </.link>
            over {@replay.golden_set.name} v{@replay.golden_set_version}
          </h1>
          <p class="text-sm text-base-content/70">
            <span id="replay-status" data-status={@replay.status}>{@replay.status}</span>
            · arm a {@replay.arm_a.key} · arm b {@replay.arm_b.key}
          </p>
        </header>

        <.card id="estimate" title="Estimate">
          <p data-figure="estimate" class="text-lg">{Replays.describe(@replay.estimate)}</p>
          <ul class="text-sm text-base-content/70">
            <li :for={line <- Replays.route_lines(@replay.estimate)}>{String.trim(line)}</li>
          </ul>
          <p :if={@replay.status == :prepared} id="not-started" class="text-sm">
            Nothing has started. The replay runs only once it is confirmed.
          </p>
          <.button
            :if={@writer? and @replay.status == :prepared and is_nil(@dialog)}
            id="start"
            phx-click="start"
          >
            Confirm the estimate and start
          </.button>
          <form
            :if={@writer? and @dialog}
            phx-auto-recover="ignore"
            id="confirm-form"
            phx-submit="confirm"
          >
            <.input name="reason" value="" label="Reason (required)" />
            <p :if={@dialog.error} id="dialog-error" class="text-error">{@dialog.error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">
                Start, {Replays.describe(@replay.estimate)}
              </button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </form>
        </.card>

        <.card id="totals" title="Totals">
          <p id="preference-totals">
            {preference_line(@results.preferences, @replay)}
          </p>
          <table class="table table-sm">
            <thead>
              <tr>
                <th>Arm</th><th>Runs</th><th>Finished</th><th>Completed</th><th>Median cost</th><th>
                  Median time
                </th>
              </tr>
            </thead>
            <tbody>
              <tr
                :for={{side, arm} <- [{:a, @replay.arm_a}, {:b, @replay.arm_b}]}
                data-arm={side}
              >
                <td>{side} {arm.key}</td>
                <td>{@results.arms[side].runs}</td>
                <td data-figure="finished">{@results.arms[side].finished}</td>
                <td data-figure="completed">{@results.arms[side].completed}</td>
                <td data-figure="cost">
                  {Format.usd(@results.arms[side].median_cost, empty: "no data")}
                </td>
                <td data-figure="time">
                  {Format.duration(@results.arms[side].median_ms, empty: "no data")}
                </td>
              </tr>
            </tbody>
          </table>
        </.card>

        <.card id="pairs" title="Pairs">
          <p :if={@results.pairs == []} class="text-base-content/60">
            No pair yet: they appear as the runs start.
          </p>
          <div :if={@results.pairs != []} class="overflow-x-auto">
            <table class="table table-sm">
              <thead>
                <tr>
                  <th>Item</th><th>Run a ({@replay.arm_a.key})</th><th>
                    Run b ({@replay.arm_b.key})
                  </th><th>Preference</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  :for={row <- @results.pairs}
                  data-item={row.pair.item_key}
                  data-preference={row.pair.preference}
                >
                  <td class="font-mono text-sm">{row.pair.item_key}</td>
                  <td data-run="a"><.run_cell run={row.a} /></td>
                  <td data-run="b"><.run_cell run={row.b} /></td>
                  <td>
                    <div class="join">
                      <button
                        :for={{choice, label} <- @choices}
                        type="button"
                        phx-click="prefer"
                        phx-value-pair={row.pair.id}
                        phx-value-choice={choice}
                        data-prefer={choice}
                        class={[
                          "btn btn-xs join-item",
                          to_string(row.pair.preference) == choice && "btn-active"
                        ]}
                      >
                        {label}
                      </button>
                    </div>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </.card>
      </div>
    </Layouts.admin>
    """
  end

  attr(:run, :map, default: nil)

  defp run_cell(%{run: nil} = assigns) do
    ~H"""
    <span class="text-base-content/60">not started</span>
    """
  end

  defp run_cell(assigns) do
    ~H"""
    <.link navigate={~p"/runs/#{@run.id}"} class="link">{@run.state}</.link>
    <span class="text-xs text-base-content/70">
      {Format.usd(@run.cost, empty: "no data")} · {Format.duration(@run.duration_ms, empty: "no data")}
    </span>
    """
  end

  @doc false
  def preference_line(preferences, replay) do
    %{a: a, b: b, same: same, both_bad: both_bad} = preferences

    lead =
      cond do
        a + b + same + both_bad == 0 -> "No preference recorded yet"
        b > a -> "Arm b (#{replay.arm_b.key}) preferred #{b} to #{a}, with #{same} the same"
        a > b -> "Arm a (#{replay.arm_a.key}) preferred #{a} to #{b}, with #{same} the same"
        true -> "Neither arm preferred, #{a} each, with #{same} the same"
      end

    if both_bad > 0, do: "#{lead}; #{both_bad} both bad.", else: "#{lead}."
  end
end
