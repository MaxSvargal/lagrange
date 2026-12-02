defmodule LagrangeConsoleWeb.Parts do
  @moduledoc "The pieces pages share: sparklines, the `not collected` mark, machine cards, the waiting summary and the land queue."
  use LagrangeConsoleWeb, :html

  alias LagrangeConsole.{Waits, Work}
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
    <span class="miss" title={gettext("not collected yet")}>†</span>
    """
  end

  attr(:text, :string, required: true)

  def tip(assigns) do
    ~H"""
    <span class="tip" tabindex="0" role="note" aria-label={@text} data-tip={@text}>?</span>
    """
  end

  attr(:label, :string, required: true)
  attr(:sub, :string, default: "")
  attr(:figure, :any, required: true)
  attr(:metric, :string, required: true)
  attr(:id, :string, required: true)
  attr(:tone, :string, default: nil)
  attr(:tip, :string, default: nil)
  slot(:inner_block, required: true)

  def tile(assigns) do
    ~H"""
    <div class="rm" data-metric={@metric}>
      <div class="l"><span>{@label}<.tip :if={@tip} text={@tip} /></span><span>{@sub}</span></div>
      <%= if @figure == :not_collected do %>
        <div class="v"><.miss /></div>
      <% else %>
        <div class={["v", @tone]}>{render_slot(@inner_block)}</div>
        <.spark id={@id} points={@figure.points} />
      <% end %>
    </div>
    """
  end

  attr(:machine, :map, required: true)
  attr(:figures, :map, required: true)
  attr(:now, :any, required: true)

  def machine_card(%{machine: %{status: :never}} = assigns) do
    ~H"""
    <article class="card never" id={"machine-#{@machine.name}"}>
      <div class="chd">
        <span class="st never"></span>
        <span class="name">{@machine.name}</span>
        <span class="role">{@machine.source.kind} · {@machine.source.owner}</span>
        <span class="status">{status(:never)}</span>
      </div>
      <div class="idle">
        {gettext(
          "Known from its orchestrator's connection. No record has arrived yet, so it has no load or work to show."
        )}
      </div>
    </article>
    """
  end

  def machine_card(assigns) do
    ~H"""
    <article class="card" id={"machine-#{@machine.name}"}>
      <div class="chd">
        <span class={["st", to_string(@machine.status)]}></span>
        <span class="status visually-hidden">{status(@machine.status)}</span>
        <span class="name">{@machine.name}</span>
        <span
          :if={@figures && is_number(@figures[:alarm]) && @figures.alarm > 0}
          class="alarm"
          data-alarm
          title={gettext("memory alarm")}
        >!</span>
        <span class="role">{role(@machine, @figures, @now)}</span>
        <a href={"/machines/#{@machine.name}"}>{gettext("details")} →</a>
      </div>
      <div :if={@figures} class="res4">
        <.tile
          label={gettext("CPU busy")}
          sub={cores_text(@figures.cores)}
          tip={
            gettext(
              "How busy the server's processor is, over all its cores. Near 100% for long means new work waits its turn."
            )
          }
          metric="cpu"
          id={"spark-#{@machine.name}-cpu"}
          figure={@figures.cpu}
          tone={@figures.cpu != :not_collected && tone(@figures.cpu.now, 0.7, 0.85)}
        >
          {Format.percent(@figures.cpu.now)}
        </.tile>
        <.tile
          label={gettext("Memory")}
          sub={
            if @figures.memory != :not_collected, do: Format.percent(@figures.memory.now), else: ""
          }
          tip={
            gettext(
              "How much of the server's memory is in use. When it runs out, work slows down or stops."
            )
          }
          metric="memory"
          id={"spark-#{@machine.name}-memory"}
          figure={@figures.memory}
          tone={@figures.memory != :not_collected && tone(@figures.memory.now, 0.75, 0.9)}
        >
          {gb(@figures.memory.bytes)}
          <small>{of_gb(@figures.memory.bytes / max(@figures.memory.now || 1, 0.0001))}</small>
        </.tile>
        <.tile
          label={gettext("Disk")}
          sub={disk_share(@figures.disk)}
          tip={gettext("How much disk space is taken. A full disk stops all work on the server.")}
          metric="disk"
          id={"spark-#{@machine.name}-disk"}
          figure={@figures.disk}
          tone={disk_tone(@figures.disk)}
        >
          {gb(@figures.disk.now)} <small :if={@figures.disk.size}>{of_gb(@figures.disk.size)}</small>
        </.tile>
        <.tile
          label={gettext("Network")}
          tip={gettext("How much data the server receives and sends each second.")}
          metric="network"
          id={"spark-#{@machine.name}-network"}
          figure={@figures.network}
        >
          ↓{mbs(@figures.network.rx)} <small>↑{mbs(@figures.network.tx)} {gettext("MB/s")}</small>
        </.tile>
      </div>
      <.pools machine={@machine} />
      <.actor :for={actor <- @machine.actors} actor={actor} now={@now} />
      <p :if={length(@machine.sources) > 1} class="muted agents">
        {gettext("agents %{names}", names: Enum.map_join(@machine.sources, ", ", & &1.name))}
      </p>
    </article>
    """
  end

  defp role(machine, figures, now) do
    [
      to_string(machine.source.kind),
      figures && figures.cores != :not_collected && cores_text(figures.cores),
      machine.source.last_received_at && Format.ago(machine.source.last_received_at, now)
    ]
    |> Enum.filter(& &1)
    |> Enum.join(" · ")
  end

  defp cores_text(:not_collected), do: ""
  defp cores_text(n), do: ngettext("%{count} core", "%{count} cores", round(n))

  @doc "The tone of a share against its warning and critical levels."
  @spec tone(number() | nil, number(), number()) :: String.t() | nil
  def tone(nil, _warn, _crit), do: nil
  def tone(v, _warn, crit) when v > crit, do: "c"
  def tone(v, warn, _crit) when v > warn, do: "w"
  def tone(_v, _warn, _crit), do: nil

  defp disk_share(%{size: size, now: now}) when is_number(size) and size > 0,
    do: Format.percent(now / size)

  defp disk_share(_disk), do: ""

  defp disk_tone(%{size: size, now: now}) when is_number(size) and size > 0,
    do: tone(now / size, 0.8, 0.9)

  defp disk_tone(_disk), do: nil

  defp gb(bytes) when is_number(bytes), do: Format.decimal(bytes / 1.0e9, 0)
  defp gb(_bytes), do: "-"

  defp of_gb(bytes), do: gettext("of %{amount} GB", amount: gb(bytes))

  defp mbs(bytes), do: Format.decimal(bytes / 1.0e6, 1)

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
    runs = assigns.actor.runs
    {shown, rest} = if assigns.fold, do: Enum.split(runs, Work.shown()), else: {runs, []}
    cap = max(assigns.actor.slots || 0, length(runs))
    cells = Enum.map(0..(cap - 1)//1, &(Enum.at(runs, &1) && Enum.at(runs, &1).kind))
    assigns = assign(assigns, shown: shown, rest: rest, cap: cap, cells: cells)

    ~H"""
    <div class="actor" data-actor={actor_id(@actor)}>
      <div class="ah">
        <span class={["ab", badge(@actor.type)]}>{String.upcase(badge_name(@actor.type))}</span>
        <span class="an">{@actor.key || actor_name(@actor.type)}</span>
        <span class="ac">
          <%= cond do %>
            <% @actor.quiet? -> %>
              <span class="muted" data-quiet>{gettext("no events yet")}</span>
            <% @actor.runs == [] -> %>
              {gettext("idle")}<span :if={@cap > 0}> · {gettext("slots")} <b>0/{@cap}</b></span>
            <% true -> %>
              <.counts runs={@actor.runs} /> · {gettext("slots")} <b>{length(@actor.runs)}/{@cap}</b>
          <% end %>
        </span>
      </div>
      <div
        :if={@cap > 0}
        class="slots"
        title={gettext("%{busy} of %{cap} slots busy", busy: length(@actor.runs), cap: @cap)}
      >
        <i :for={kind <- @cells} class={kind && "k-#{kind}"}></i>
      </div>
      <%= if @actor.runs == [] do %>
        <div class="idle">{gettext("Idle")}</div>
      <% else %>
        <ol class="runs">
          <.run :for={run <- @shown} run={run} now={@now} />
        </ol>
        <details :if={@rest != []} class="more">
          <summary>
            {ngettext("+%{count} more running", "+%{count} more running", length(@rest))}
          </summary>
          <ol class="runs">
            <.run :for={run <- @rest} run={run} now={@now} />
          </ol>
        </details>
      <% end %>
    </div>
    """
  end

  attr(:runs, :list, required: true)

  defp counts(assigns) do
    assigns =
      assign(assigns,
        parts:
          for(
            kind <- [:task, :sub, :check, :deploy],
            n = Enum.count(assigns.runs, &(&1.kind == kind)),
            n > 0,
            do: {kind, n}
          )
      )

    ~H"""
    <span :for={{{kind, n}, i} <- Enum.with_index(@parts)}>{if i > 0, do: " · "}<b>{n}</b> {kind_name(
      kind,
      n
    )}</span>
    """
  end

  defp kind_name(:task, n), do: ngettext("task", "tasks", n)
  defp kind_name(:sub, n), do: ngettext("subagent", "subagents", n)
  defp kind_name(:check, n), do: ngettext("check", "checks", n)
  defp kind_name(:deploy, n), do: ngettext("deploy", "deploys", n)

  attr(:run, :map, required: true)
  attr(:now, :any, required: true)

  def run(assigns) do
    ~H"""
    <li class={"k-#{@run.kind}"} data-run={@run.id} title={@run.label}>
      <span class="k"></span>
      <span class="lb">{@run.label}<span :if={@run.step} class="muted"> · {@run.step}</span></span>
      <span class="pgb"><i :if={@run.ends_at} style={"width:#{progress(@run, @now)}%"}></i></span>
      <%= if @run.ends_at do %>
        <span class="left" data-ends={DateTime.to_iso8601(@run.ends_at)}>{Format.until(
          @run.ends_at,
          @now
        )} · {clock(@run.ends_at)}</span>
      <% else %>
        <span class="left none">{gettext("no ETA yet")}</span>
      <% end %>
    </li>
    """
  end

  @wait_ticks [{60, "1m"}, {3600, "1h"}, {21_600, "6h"}, {86_400, "1d"}, {604_800, "7d"}]

  attr(:summary, :map, required: true)

  def wait_summary(%{summary: %{open: 0}} = assigns) do
    ~H"""
    <div class="idle" id="wait-summary">
      {gettext("Nothing is waiting for an answer. That is good: no work is held up.")}
    </div>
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
        <div class="l">
          {gettext("Median wait, person")}<.tip text={
            gettext("How long a question that only a person can answer usually waits.")
          } />
        </div>
        <div class="v" data-median-person>
          {Format.duration(@summary.median["person"])}
        </div>
      </div>
      <div>
        <div class="l">
          {gettext("Median wait, orchestrator")}<.tip text={
            gettext("How long a question the AI coordinator can settle usually waits.")
          } />
        </div>
        <div
          class="v"
          data-median-orchestrator
        >
          {Format.duration(@summary.median["orchestrator"])}
        </div>
      </div>
      <div>
        <div class="l">{gettext("Oldest")}</div><div class="v" data-oldest>
          {Format.duration(@summary.oldest)}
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
        <span class="num">{Format.duration(Waits.median(g.ages))}</span>
        <span class={["num", Enum.max(g.ages) > @limit && "over"]}>{Format.duration(Enum.max(g.ages))}</span>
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
          <span class="muted">{gettext("batch in proof")}</span>
          <b data-landing>{@queue.landing["branch"]}</b>
          <span class="muted">{ngettext("%{count} change", "%{count} changes", 1)}</span>
          <span class="spacer"></span>
          <span :if={@queue.landing["ends_at"]} class="tag run" data-step-end>
            {gettext("main moves ~%{time}", time: clock(@queue.landing["ends_at"]))}
          </span>
        <% else %>
          <span class="muted">{gettext("nothing in proof")}</span>
        <% end %>
      </div>
      <div :if={@queue.steps != []} class="pipe" data-checks>
        <div
          :for={s <- @queue.steps}
          class={["stg", if(s.current, do: "run", else: "done")]}
          data-check={s.step}
          data-current={s.current}
        >
          <b>{s.step}</b>
          <%= if s.current do %>
            <span data-step>{stage_left(s, @queue.landing, @now)}</span>
            <div :if={@queue.landing["ends_at"]} class="pg">
              <i style={"width:#{stage_share(s, @queue.landing, @now)}%"}></i>
            </div>
          <% else %>
            <span data-time>✓ {s.seconds && Format.duration(s.seconds)}</span>
          <% end %>
        </div>
      </div>
      <div class="lcols">
        <div>
          <h3>{gettext("In this batch")}</h3>
          <ul class="rows">
            <li :if={@queue.landing}>
              <span class="grow">{@queue.landing["change"] || @queue.landing["branch"]}</span>
            </li>
            <li :if={!@queue.landing} class="muted">{gettext("nothing in proof")}</li>
          </ul>
        </div>
        <div data-collecting={length(@queue.queued)}>
          <h3>{gettext("Next batch · collecting")}</h3>
          <ul class="rows">
            <li :for={entry <- @queue.queued}>
              <span class="tag ok">{gettext("cheap ✓")}</span>
              <span class="grow">{entry["branch"]}</span>
              <span class="muted">{entry["change"]}</span>
            </li>
            <li :if={@queue.queued == []} class="muted">{gettext("nothing finished yet")}</li>
          </ul>
        </div>
        <div data-recent>
          <h3>{gettext("Recent")}</h3>
          <ul class="rows">
            <li :for={r <- @queue.recent} data-branch={r.branch} data-outcome={r.outcome}>
              <span class={["tag", if(r.outcome == "landed", do: "ok", else: "warn")]}>
                {land_outcome(r.outcome)}
              </span>
              <span class="grow">
                <b>{r.branch}</b>
                <span :if={r.outcome != "landed"} class="muted">
                  {r.step}{r.finding && ": #{r.finding}"}
                </span>
              </span>
              <span class="muted">{Format.ago(r.at, @now)}</span>
            </li>
            <li :if={@queue.recent == []} class="muted">{gettext("none in 24 h")}</li>
          </ul>
        </div>
      </div>
    </div>
    """
  end

  defp stage_left(step, %{"ends_at" => %DateTime{} = ends_at}, now) do
    gettext("%{done} of ~%{total}",
      done: Format.duration(DateTime.diff(now, step.at)),
      total: Format.duration(max(DateTime.diff(ends_at, step.at), 1))
    )
  end

  defp stage_left(step, _landing, now),
    do:
      gettext("since %{time} · %{done}",
        time: clock(step.at),
        done: Format.duration(DateTime.diff(now, step.at))
      )

  defp stage_share(step, %{"ends_at" => %DateTime{} = ends_at}, now) do
    total = max(DateTime.diff(ends_at, step.at), 1)
    min(round(DateTime.diff(now, step.at) * 100 / total), 100)
  end

  defp stage_share(_step, _landing, _now), do: 0

  defp land_outcome("landed"), do: gettext("landed")
  defp land_outcome("failed"), do: gettext("failed")
  defp land_outcome("waiting"), do: gettext("waiting")
  defp land_outcome("closed"), do: gettext("left the queue")
  defp land_outcome(other), do: other

  defp clock(at), do: Calendar.strftime(at, "%H:%M")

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

  defp badge_name(:loop), do: gettext("loop")
  defp badge_name(:orchestrator), do: gettext("orch")
  defp badge_name(:seat), do: gettext("seat")
  defp badge_name(:deployer), do: gettext("deploy")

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
