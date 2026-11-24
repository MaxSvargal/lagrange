defmodule LagrangeConsoleWeb.Parts do
  @moduledoc "The pieces pages share: sparklines, the `not collected` mark, machine cards, the waiting summary and the land queue."
  use LagrangeConsoleWeb, :html

  alias LagrangeConsole.{Figures, Waits, Work}
  alias LagrangeConsoleWeb.Chart

  attr(:id, :string, required: true)
  attr(:points, :list, required: true)

  def spark(assigns) do
    assigns =
      assign(assigns, :plot, %{
        kind: "spark",
        points: Enum.map(assigns.points, &[DateTime.to_unix(&1.at, :millisecond), &1.value])
      })

    ~H"""
    <Chart.plot id={@id} class="sp" plot={@plot} aria-hidden="true" />
    """
  end

  def miss(assigns) do
    ~H"""
    <span
      class="miss"
      title={
        gettext("The platform does not collect this figure yet. That is not an error: it is planned.")
      }
    >{gettext("not collected")}</span>
    """
  end

  attr(:label, :string, required: true)
  attr(:figure, :any, required: true)
  attr(:format, :any, required: true)
  attr(:metric, :string, required: true)
  attr(:id, :string, required: true)

  def tile(assigns) do
    ~H"""
    <div class="rm" data-metric={@metric}>
      <div class="l"><span>{@label}</span></div>
      <%= if @figure == :not_collected do %>
        <div class="v"><.miss /></div>
      <% else %>
        <div class="v">{@format.(@figure)}</div>
        <.spark id={@id} points={@figure.points} />
      <% end %>
    </div>
    """
  end

  attr(:machine, :map, required: true)
  attr(:figures, :map, required: true)
  attr(:now, :any, required: true)

  def machine_card(assigns) do
    ~H"""
    <article class={["card", @machine.status == :never && "never"]} id={"machine-#{@machine.name}"}>
      <div class="chd">
        <span class={["st", to_string(@machine.status)]}></span>
        <span class="name">{@machine.name}</span>
        <span class="role">{@machine.source.kind} · {@machine.source.owner}</span>
        <span class="status">{status(@machine.status)}</span>
        <span :if={@machine.source.last_received_at} class="muted">{gettext("last batch %{ago}",
          ago: ago(@machine.source.last_received_at, @now)
        )}</span>
        <a href={"/machines/#{@machine.name}"}>{gettext("details")} →</a>
      </div>
      <div :if={@figures} class="res4">
        <.tile
          label={gettext("CPU busy")}
          metric="cpu"
          id={"spark-#{@machine.name}-cpu"}
          figure={@figures.cpu}
          format={&Figures.percent(&1.now)}
        />
        <.tile
          label={gettext("Memory used")}
          metric="memory"
          id={"spark-#{@machine.name}-memory"}
          figure={@figures.memory}
          format={&Figures.percent(&1.now)}
        />
        <.tile
          label={gettext("Disk used")}
          metric="disk"
          id={"spark-#{@machine.name}-disk"}
          figure={@figures.disk}
          format={&Figures.gb(&1.now)}
        />
        <.tile
          label={gettext("Network")}
          metric="network"
          id={"spark-#{@machine.name}-network"}
          figure={@figures.network}
          format={&gettext("%{rate} B/s", rate: round(&1.now))}
        />
      </div>
      <.pools machine={@machine} />
      <.actor :for={actor <- @machine.actors} actor={actor} now={@now} />
      <p :if={@machine.actors == []} class="idle">{gettext("nothing running")}</p>
      <p :if={length(@machine.sources) > 1} class="muted agents">
        {gettext("agents %{names}", names: Enum.map_join(@machine.sources, ", ", & &1.name))}
      </p>
    </article>
    """
  end

  attr(:machine, :map, required: true)

  def pools(assigns) do
    ~H"""
    <p
      :for={pool <- @machine.pools}
      class="pool"
      data-pool={pool.repo}
      title={gettext("Copies of the project kept built and ready, so work on a task starts at once.")}
    >
      <span class="ab pool">{gettext("warm-slot pool")}</span>
      <span class="an">{pool.repo}</span>
      <span class="ac">{ngettext("%{count} slot", "%{count} slots", pool.slots)}</span>
    </p>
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
          <%= cond do %>
            <% @actor.quiet? -> %>
              <span class="muted" data-quiet>{gettext("no events yet")}</span>
            <% @actor.slots -> %>
              {ngettext("%{busy} of %{count} slot", "%{busy} of %{count} slots", @actor.slots,
                busy: length(@actor.runs)
              )}
            <% @actor.runs == [] -> %>
              <span class="muted">{gettext("idle")}</span>
            <% true -> %>
              {ngettext("%{count} running", "%{count} running", length(@actor.runs))}
          <% end %>
        </span>
      </div>
      <ul class="runs">
        <.run :for={run <- @shown} run={run} now={@now} />
      </ul>
      <details :if={@rest != []} class="more">
        <summary>
          {ngettext("+%{count} more running", "+%{count} more running", length(@rest))}
        </summary>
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
        <span class="left" data-ends={DateTime.to_iso8601(@run.ends_at)}>{gettext("ends %{when}",
          when: until(@run.ends_at, @now)
        )}</span>
      <% else %>
        <span class="left none">{gettext("no expected end")}</span>
      <% end %>
    </li>
    """
  end

  @wait_ticks [{60, "1m"}, {3600, "1h"}, {21_600, "6h"}, {86_400, "1d"}, {604_800, "7d"}]

  attr(:summary, :map, required: true)

  def wait_summary(%{summary: %{open: 0}} = assigns) do
    ~H"""
    <div class="idle" id="wait-summary">{gettext("Nothing waits.")}</div>
    """
  end

  def wait_summary(assigns) do
    assigns = assign(assigns, ticks: @wait_ticks, limit: Waits.overdue_hours() * 3600)

    ~H"""
    <div class="wsum" id="wait-summary">
      <span class="big" data-open>{@summary.open}</span>
      <div>
        <div class="split">
          <i class="who-p" style={"width:#{share(@summary.person, @summary.open)}%"}></i>
          <i class="who-o" style={"width:#{share(@summary.orchestrator, @summary.open)}%"}></i>
        </div>
        <div class="legend" style="margin-top:5px">
          <span data-person><i class="who-p"></i>{gettext("%{count} person only",
            count: @summary.person
          )}</span>
          <span data-orchestrator><i class="who-o"></i>{gettext("%{count} orchestrator can",
            count: @summary.orchestrator
          )}</span>
          <span style="color:var(--crit)">{ngettext(
            "over %{count} h:",
            "over %{count} h:",
            Waits.overdue_hours()
          )}
          <b data-overdue>{@summary.overdue}</b></span>
        </div>
      </div>
    </div>
    <div class="wstats">
      <div>
        <div class="l">{gettext("Median wait, person")}</div><div class="v" data-median-person>
          {Waits.age(@summary.median["person"])}
        </div>
      </div>
      <div>
        <div class="l">{gettext("Median wait, orchestrator")}</div><div
          class="v"
          data-median-orchestrator
        >
          {Waits.age(@summary.median["orchestrator"])}
        </div>
      </div>
      <div>
        <div class="l">{gettext("Oldest")}</div><div class="v" data-oldest>
          {Waits.age(@summary.oldest)}
        </div>
      </div>
    </div>
    <div class="wk">
      <span class="hd">{gettext("Kind")}</span>
      <span class="hd num">{gettext("n")}</span>
      <div class="sticks">
        <span :for={{seconds, label} <- @ticks} style={"left:#{age_at(seconds)}%"}>{tick(label)}</span>
      </div>
      <span class="hd num">{gettext("median")}</span>
      <span class="hd num">{gettext("oldest")}</span>
      <%= for g <- @summary.groups do %>
        <span data-kind={g.kind}>
          {item_kind(g.kind)}
          <span class={["who", if(g.who == "person", do: "person", else: "orch")]}>{who_mark(g.who)}</span>
        </span>
        <span class="num">{length(g.ages)}</span>
        <div
          class={["strip", if(g.who == "person", do: "p", else: "o")]}
          title={
            gettext(
              "Each dot is one open item, placed by how long it waits; the red zone means too long."
            )
          }
        >
          <span class="ovz" style={"left:#{age_at(@limit)}%"}></span>
          <b :for={age <- g.ages} style={"left:#{age_at(age)}%"}></b>
        </div>
        <span class="num">{Waits.age(Waits.median(g.ages))}</span>
        <span class={["num", Enum.max(g.ages) > @limit && "over"]}>{Waits.age(Enum.max(g.ages))}</span>
      <% end %>
    </div>
    """
  end

  @doc "The age axis ticks, `{seconds, label}`."
  @spec wait_ticks() :: [{pos_integer(), String.t()}]
  def wait_ticks, do: @wait_ticks

  @doc "Where `seconds` of age falls, in percent, on the log scale from 1 min to 7 d."
  @spec age_at(number()) :: float()
  def age_at(seconds) do
    low = :math.log10(60)
    high = :math.log10(7 * 86_400)
    at = (:math.log10(max(seconds, 60)) - low) / (high - low) * 100
    Float.round(min(max(at, 0.0), 100.0), 2)
  end

  defp share(_n, 0), do: 0
  defp share(n, total), do: Float.round(n * 100 / total, 2)

  attr(:queue, :map, required: true)
  attr(:now, :any, required: true)

  def land_queue(assigns) do
    ~H"""
    <div class="land" data-repo={@queue.repo}>
      <div class="lh">
        <span class="ab loop">{String.upcase(@queue.repo)}</span>
        <%= if @queue.landing do %>
          <span class="muted">{gettext("landing")}</span>
          <b data-landing>{@queue.landing["branch"]}</b>
          <span class="tag run" data-step>{gettext("at %{step}", step: @queue.landing["step"])}</span>
          <%= if @queue.landing["ends_at"] do %>
            <span class="tag" data-step-end>{gettext("ends %{when}",
              when: until(@queue.landing["ends_at"], @now)
            )}</span>
          <% else %>
            <span class="tag">{gettext("no expected end")}</span>
          <% end %>
        <% else %>
          <span class="muted">{gettext("nothing landing")}</span>
        <% end %>
      </div>
      <div class="lcols">
        <div>
          <h3>{gettext("Next batch · collecting")}</h3>
          <p data-collecting>
            {ngettext(
              "%{count} collecting for the next batch",
              "%{count} collecting for the next batch",
              length(@queue.queued)
            )}
          </p>
          <ul class="rows">
            <li :for={entry <- @queue.queued}>
              <span class="grow">{entry["branch"]}</span><span class="muted">{entry["change"]}</span>
            </li>
          </ul>
        </div>
        <div>
          <h3>{gettext("Cheap checks")}</h3><.miss />
        </div>
        <div>
          <h3>{gettext("Recent")}</h3><.miss />
        </div>
      </div>
    </div>
    """
  end

  @doc "The words for a source status."
  @spec status(atom()) :: String.t()
  def status(:never), do: gettext("never reported")
  def status(:online), do: gettext("online")
  def status(:late), do: gettext("late")
  def status(:offline), do: gettext("offline")
  def status(status), do: to_string(status)

  defp badge(:loop), do: "loop"
  defp badge(:orchestrator), do: "orch"
  defp badge(:seat), do: "seat"
  defp badge(:deployer), do: "deploy"

  defp actor_name(:loop), do: gettext("loop")
  defp actor_name(:orchestrator), do: gettext("orchestrator")
  defp actor_name(:seat), do: gettext("heavy-run seat")
  defp actor_name(:deployer), do: gettext("deployer")

  @doc "The mark of who can answer: a person, or the orchestrator."
  @spec who_mark(String.t()) :: String.t()
  def who_mark("person"), do: gettext("person")
  def who_mark(_who), do: gettext("orch")

  @doc "The words for a kind of item that waits."
  @spec item_kind(String.t()) :: String.t()
  def item_kind("hold"), do: gettext("hold")
  def item_kind("ask"), do: gettext("ask")
  def item_kind("item"), do: gettext("item")
  def item_kind("all"), do: gettext("all")
  def item_kind(kind), do: String.replace(kind, "_", " ")

  @doc "The words for an age tick or a range name."
  @spec tick(String.t()) :: String.t()
  def tick("1m"), do: gettext("1m")
  def tick("1h"), do: gettext("1h")
  def tick("6h"), do: gettext("6h")
  def tick("1d"), do: gettext("1d")
  def tick("7d"), do: gettext("7d")
  def tick("14d"), do: gettext("14d")
  def tick("30d"), do: gettext("30d")
  def tick(name), do: name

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
      seconds <= 0 -> gettext("overdue")
      seconds < 5400 -> ngettext("in %{count} min", "in %{count} min", round(seconds / 60))
      true -> gettext("in %{hours} h", hours: Float.round(seconds / 3600, 1))
    end
  end

  @doc "How long ago `at` was from `now`."
  @spec ago(DateTime.t(), DateTime.t()) :: String.t()
  def ago(at, now), do: gettext("%{age} ago", age: Waits.age(max(DateTime.diff(now, at), 0)))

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
    <span class="seg" aria-label={gettext("Range")}>
      <a
        :for={{name, _seconds} <- @ranges}
        href={"#{@path}?range=#{name}"}
        aria-pressed={to_string(name == @range)}
      >{tick(name)}</a>
    </span>
    """
  end
end
