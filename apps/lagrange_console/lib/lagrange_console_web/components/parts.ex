defmodule LagrangeConsoleWeb.Parts do
  @moduledoc "The pieces pages share: sparklines, the `not collected` mark, machine cards, the waiting summary and the land queue."
  use LagrangeConsoleWeb, :html

  alias LagrangeConsole.{Figures, Waits, Work}

  attr(:points, :list, required: true)

  def spark(assigns) do
    values = Enum.map(assigns.points, & &1.value)
    {low, high} = if values == [], do: {0, 1}, else: Enum.min_max(values)
    span = if high == low, do: 1, else: high - low
    n = max(length(values) - 1, 1)

    line =
      values
      |> Enum.with_index()
      |> Enum.map_join(" ", fn {v, i} ->
        "#{Float.round(i * 100 / n, 2)},#{Float.round(28 - (v - low) * 26 / span, 2)}"
      end)

    assigns = assign(assigns, :line, line)

    ~H"""
    <svg class="sp" viewBox="0 0 100 30" preserveAspectRatio="none" aria-hidden="true">
      <polyline points={@line} fill="none" stroke="var(--c1)" stroke-width="1.5" vector-effect="non-scaling-stroke" />
    </svg>
    """
  end

  def miss(assigns) do
    ~H"""
    <span class="miss" title="the platform does not collect this figure yet">not collected</span>
    """
  end

  attr(:label, :string, required: true)
  attr(:figure, :any, required: true)
  attr(:format, :any, required: true)
  attr(:metric, :string, required: true)

  def tile(assigns) do
    ~H"""
    <div class="rm" data-metric={@metric}>
      <div class="l"><span>{@label}</span></div>
      <%= if @figure == :not_collected do %>
        <div class="v"><.miss /></div>
      <% else %>
        <div class="v">{@format.(@figure)}</div>
        <.spark points={@figure.points} />
      <% end %>
    </div>
    """
  end

  attr(:machine, :map, required: true)
  attr(:figures, :map, required: true)
  attr(:now, :any, required: true)

  def machine_card(assigns) do
    ~H"""
    <article class={["card", @machine.status == :never && "never"]} id={"machine-#{@machine.source.name}"}>
      <div class="chd">
        <span class={["st", to_string(@machine.status)]}></span>
        <span class="name">{@machine.source.name}</span>
        <span class="role">{@machine.source.kind} · {@machine.source.owner}</span>
        <span class="status">{status(@machine.status)}</span>
        <span :if={@machine.source.last_received_at} class="muted">last batch {ago(@machine.source.last_received_at, @now)}</span>
        <a href={"/machines/#{@machine.source.name}"}>details →</a>
      </div>
      <div :if={@figures} class="res4">
        <.tile label="CPU busy" metric="cpu" figure={@figures.cpu} format={&Figures.percent(&1.now)} />
        <.tile label="Memory used" metric="memory" figure={@figures.memory} format={&Figures.percent(&1.now)} />
        <.tile label="Disk used" metric="disk" figure={@figures.disk} format={&Figures.gb(&1.now)} />
        <.tile label="Network" metric="network" figure={@figures.network} format={&"#{round(&1.now)} B/s"} />
      </div>
      <.actor :for={actor <- @machine.actors} actor={actor} now={@now} />
      <p :if={@machine.actors == []} class="idle">nothing running</p>
    </article>
    """
  end

  attr(:actor, :map, required: true)
  attr(:now, :any, required: true)
  attr(:fold, :boolean, default: true)

  def actor(assigns) do
    {shown, rest} =
      if assigns.fold,
        do: Enum.split(assigns.actor.runs, Work.shown()),
        else: {assigns.actor.runs, []}

    assigns = assign(assigns, shown: shown, rest: rest)

    ~H"""
    <div class="actor" data-actor={actor_id(@actor)}>
      <div class="ah">
        <span class={["ab", badge(@actor.type)]}>{actor_name(@actor.type)}</span>
        <span class="an">{@actor.key || actor_name(@actor.type)}</span>
        <span class="ac">
          <b>{length(@actor.runs)}</b><%= if @actor.slots do %> of {@actor.slots} slots<% else %> running<% end %>
        </span>
      </div>
      <ul class="runs">
        <.run :for={run <- @shown} run={run} now={@now} />
      </ul>
      <details :if={@rest != []} class="more">
        <summary>+{length(@rest)} more running</summary>
        <ul class="runs">
          <.run :for={run <- @rest} run={run} now={@now} />
        </ul>
      </details>
    </div>
    """
  end

  attr(:run, :map, required: true)
  attr(:now, :any, required: true)

  def run(assigns) do
    ~H"""
    <li class={"k-#{@run.kind}"} data-run={@run.id}>
      <span class="k"></span>
      <span class="lb">{@run.label}<span :if={@run.step} class="muted"> · {@run.step}</span></span>
      <span class="pgb"><i style={"width:#{progress(@run, @now)}%"}></i></span>
      <%= if @run.ends_at do %>
        <span class="left" data-ends={DateTime.to_iso8601(@run.ends_at)}>ends {until(@run.ends_at, @now)}</span>
      <% else %>
        <span class="left none">no expected end</span>
      <% end %>
    </li>
    """
  end

  attr(:summary, :map, required: true)

  def wait_summary(assigns) do
    ~H"""
    <div class="wsum" id="wait-summary">
      <span class="big" data-open>{@summary.open}</span>
      <span>open</span>
      <span class="who person" data-person>{@summary.person} person only</span>
      <span class="who orch" data-orchestrator>{@summary.orchestrator} orchestrator can</span>
    </div>
    <div class="wstats">
      <div><div class="l">median wait, person</div><div class="v" data-median-person>{Waits.age(@summary.median["person"])}</div></div>
      <div><div class="l">median wait, orchestrator</div><div class="v" data-median-orchestrator>{Waits.age(@summary.median["orchestrator"])}</div></div>
      <div><div class="l">oldest</div><div class="v" data-oldest>{Waits.age(@summary.oldest)}</div></div>
      <div><div class="l">overdue</div><div class="v" data-overdue>{@summary.overdue}</div></div>
    </div>
    <ul class="rows">
      <li :for={{kind, n} <- @summary.per_kind}><span class="grow">{kind}</span><span class="num">{n}</span></li>
    </ul>
    """
  end

  attr(:queue, :map, required: true)
  attr(:now, :any, required: true)

  def land_queue(assigns) do
    ~H"""
    <div class="land" data-repo={@queue.repo}>
      <div class="lh">
        <span class="ab loop">{String.upcase(@queue.repo)}</span>
        <%= if @queue.landing do %>
          <span class="muted">landing</span>
          <b data-landing>{@queue.landing["branch"]}</b>
          <span class="tag run" data-step>at {@queue.landing["step"]}</span>
          <%= if @queue.landing["ends_at"] do %>
            <span class="tag" data-step-end>ends {until(@queue.landing["ends_at"], @now)}</span>
          <% else %>
            <span class="tag">no expected end</span>
          <% end %>
        <% else %>
          <span class="muted">nothing landing</span>
        <% end %>
      </div>
      <div class="lcols">
        <div>
          <h3>Next batch · collecting</h3>
          <p data-collecting>{length(@queue.queued)} collecting for the next batch</p>
          <ul class="rows">
            <li :for={entry <- @queue.queued}><span class="grow">{entry["branch"]}</span><span class="muted">{entry["change"]}</span></li>
          </ul>
        </div>
        <div><h3>Cheap checks</h3><.miss /></div>
        <div><h3>Recent</h3><.miss /></div>
      </div>
    </div>
    """
  end

  @doc "The words for a source status."
  @spec status(atom()) :: String.t()
  def status(:never), do: "never reported"
  def status(status), do: to_string(status)

  defp badge(:loop), do: "loop"
  defp badge(:orchestrator), do: "orch"
  defp badge(:seat), do: "seat"
  defp badge(:deployer), do: "deploy"

  defp actor_name(:loop), do: "loop"
  defp actor_name(:orchestrator), do: "orchestrator"
  defp actor_name(:seat), do: "heavy-run seat"
  defp actor_name(:deployer), do: "deployer"

  defp actor_id(%{type: type, key: key}), do: Enum.join(Enum.reject([type, key], &is_nil/1), ":")

  defp progress(%{since: since, ends_at: ends_at}, now)
       when not is_nil(since) and not is_nil(ends_at) do
    total = max(DateTime.diff(ends_at, since), 1)
    min(round(DateTime.diff(now, since) * 100 / total), 100)
  end

  defp progress(_run, _now), do: 0

  @doc "How long until `at` from `now`, in minutes or hours."
  @spec until(DateTime.t(), DateTime.t()) :: String.t()
  def until(at, now) do
    seconds = DateTime.diff(at, now)

    cond do
      seconds <= 0 -> "overdue"
      seconds < 5400 -> "in #{round(seconds / 60)} min"
      true -> "in #{Float.round(seconds / 3600, 1)} h"
    end
  end

  @doc "How long ago `at` was from `now`."
  @spec ago(DateTime.t(), DateTime.t()) :: String.t()
  def ago(at, now), do: "#{Waits.age(max(DateTime.diff(now, at), 0))} ago"

  @doc "`n` tokens grouped by thousands: `60 000`."
  @spec tokens(number()) :: String.t()
  def tokens(n) do
    n
    |> round()
    |> Integer.to_string()
    |> String.reverse()
    |> String.replace(~r/(\d{3})(?=\d)/, "\\1 ")
    |> String.reverse()
  end

  @doc "`at` as a day and time: `Nov 19 14:05`."
  @spec day(DateTime.t() | nil) :: String.t()
  def day(nil), do: "-"
  def day(at), do: Calendar.strftime(at, "%b %-d %H:%M")

  attr(:path, :string, required: true)
  attr(:range, :string, required: true)
  attr(:ranges, :list, required: true)

  def ranges(assigns) do
    ~H"""
    <span class="seg" aria-label="Range">
      <a :for={{name, _seconds} <- @ranges} href={"#{@path}?range=#{name}"} aria-pressed={to_string(name == @range)}>{name}</a>
    </span>
    """
  end
end
