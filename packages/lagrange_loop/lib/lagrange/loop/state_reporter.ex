defmodule Lagrange.Loop.StateReporter do
  @moduledoc """
  The loop's state on the wire (`observability/FR-022`): each minute one
  `state` event per subject whose value changed since the last report, in
  the events file the observe agent forwards, and one `closed` event for a
  subject gone since. Subjects: the open changes, the open holds, the
  parked asks, the forecast of each change and of the repository (`coding-loop/FR-936`), the open inbox items, the running task runs, subagents,
  seat runs and gate runs (`observability/FR-039`), the land queue
  entries, the loop's slots and the seat's median per run kind under its
  host, and each account's use of its limit window. A land entry that
  leaves the queue closes with its outcome (`observability/FR-042`).
  """
  @moduledoc tier: :internal
  use GenServer

  require Ash.Query
  require Logger

  alias Gatehouse.Events
  alias Gatehouse.HeavyRun.{Queue, Seat}
  alias Gatehouse.HeavyRun.Queue.Tickets
  alias Gatehouse.OpenSpec.{Land, Roadmap}
  alias Lagrange.Loop.{ForecastReport, Git, Inbox, LimitHold, Limits, PlanItems, Tasks}
  alias Lagrange.Loop.Store.{Event, Hold, Item, TaskRun}

  @interval_ms 60_000
  @median_of 5
  @file_name "state-reported.json"
  @agent_runs "agent-runs"
  @gate_runs "gate-runs"
  @stale_s 86_400
  @outcomes_read 200

  @doc "Starts the reporter for the checkout at `root:`, reporting every minute."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

  @impl GenServer
  def init(opts) do
    send(self(), :report)
    {:ok, opts}
  end

  @impl GenServer
  def handle_info(:report, opts) do
    try do
      report(opts[:root], opts)
    rescue
      error -> Logger.warning("loop state not reported: #{Exception.message(error)}")
    end

    Process.send_after(self(), :report, @interval_ms)
    {:noreply, opts}
  end

  @doc """
  Appends the state events of `root` that changed since the last report.
  `seat:` the seat history rows (default `Gatehouse.HeavyRun.Seat.history/0`),
  `slots:` the machine's limit of loops (default `Lagrange.Loop.Limits.limit/0`),
  `tickets:` the heavy-run tickets (default the seat's queue), `host:` the
  host name (default `Gatehouse.HeavyRun.Seat.name/1`).
  """
  @spec report(Path.t(), keyword()) :: :ok
  def report(root, opts \\ []) do
    with path when is_binary(path) <- Events.path(root) do
      kept = Path.join(Path.dirname(path), @file_name)
      last = read(kept)
      now = subjects(root, Path.dirname(path), last, opts)

      gone = for {subject, value} <- last, not Map.has_key?(now, subject), do: {subject, value}

      failed =
        for {subject, value} <- now,
            last[subject] != value,
            append(root, subject, value) != :ok,
            do: subject

      unclosed =
        for {subject, value} <- gone,
            append(root, subject, closing(root, subject, value)) != :ok,
            into: %{},
            do: {subject, value}

      write(kept, now |> Map.drop(failed) |> Map.merge(unclosed))
    end

    :ok
  end

  defp append(root, subject, value),
    do: Events.append(root, "state", value, source: "loop.state", extra: %{"subject" => subject})

  # `observability/FR-042`: a land entry closes with the outcome the land log
  # recorded for its branch since it was queued; any other subject as `closed`.
  defp closing(root, "land.entry/" <> _, %{"branch" => branch, "queued" => queued} = value)
       when is_binary(queued) do
    case own_outcome(root, branch, queued) do
      nil ->
        %{"status" => "closed"}

      outcome ->
        %{
          "status" => key(outcome["outcome"]),
          "branch" => key(branch),
          "change" => value["change"],
          "step" => key(outcome["step"]),
          "finding" => key(outcome["finding"])
        }
        |> Map.reject(fn {_k, v} -> is_nil(v) end)
    end
  end

  defp closing(_root, _subject, _value), do: %{"status" => "closed"}

  defp own_outcome(root, branch, queued) do
    with {:ok, since, _} <- DateTime.from_iso8601(queued) do
      root
      |> Land.Store.dir()
      |> Land.Store.outcomes(@outcomes_read)
      |> Enum.filter(&(&1["branch"] == branch and not before?(&1["time"], since)))
      |> List.last()
    else
      _ -> nil
    end
  end

  defp before?(time, since) do
    case DateTime.from_iso8601(to_string(time)) do
      {:ok, at, _} -> DateTime.before?(at, since)
      _ -> true
    end
  end

  defp subjects(root, dir, last, opts) do
    repo = repo(root)
    seat = Keyword.get(opts, :seat, &Seat.history/0)
    tickets = Keyword.get(opts, :tickets, fn -> Tickets.all(Queue.dir()) end)
    host = Keyword.get_lazy(opts, :host, fn -> Seat.name(root) end)
    forecast = forecast(root, opts)

    Map.new(
      changes(root, repo, last, forecast) ++
        forecast_repo(repo, forecast) ++
        holds(root, repo) ++
        items(root, repo) ++
        plans(root, repo) ++
        task_runs(root, repo) ++
        agent_runs(dir, repo) ++
        gate_runs(dir, repo) ++
        seat_runs(tickets.(), repo) ++
        slots(host, repo, opts) ++
        land(root, repo) ++
        medians(host, seat.()) ++
        limits()
    )
  end

  defp repo(root),
    do: root |> Events.context() |> Map.get("repo") |> to_string() |> Path.basename()

  defp forecast(root, opts) do
    opts =
      Keyword.put_new_lazy(opts, :limit, fn -> Keyword.get(opts, :slots, &Limits.limit/0).() end)

    ForecastReport.current(root, opts)
  rescue
    error ->
      Logger.warning("forecast not computed: #{Exception.message(error)}")
      ForecastReport.read(root)
  end

  defp forecast_repo(_repo, nil), do: []

  defp forecast_repo(repo, %{"forecast" => forecast} = kept) do
    value =
      forecast
      |> Map.take(~w(streams repo milestones critical unplaced held))
      |> Map.merge(Map.take(kept, ~w(computed base window_days)))
      |> Map.put("status", "known")

    [{"forecast.repo/#{repo}", value}]
  end

  defp changes(root, repo, last, forecast) do
    spent = spent(root)

    for change <- Roadmap.build(root).changes do
      subject = "openspec.change/#{repo}/#{change.id}"
      status = change.status || "draft"
      dir = Path.join(["openspec", "changes", change.id])

      {approved_by, since} =
        case last[subject] do
          %{"status" => ^status} = known ->
            {known["approved_by"], known["status_since"]}

          _ ->
            {approved_by(root, dir), status_since(root, dir, status)}
        end

      {subject,
       %{
         "status" => key(status),
         "level" => key(change.radius),
         "depends_on" => Enum.map(change.depends_on, &key/1),
         "ticked" => change.tasks.ticked,
         "total" => change.tasks.total,
         "priority" => Tasks.priority(root, change.id),
         "stream" => key(change.stream),
         "milestone" => key(change.milestone),
         "forecast" => get_in(forecast, ["forecast", "changes", change.id]),
         "estimate" => estimate(root, dir),
         "spent_tokens" => spent[change.id][:tokens] || 0,
         "spent_usd" => spent[change.id][:usd] || 0,
         "approved_by" => approved_by,
         "status_since" => since
       }}
    end
  end

  defp estimate(root, dir) do
    case File.read(Path.join([root, dir, "tasks.md"])) do
      {:ok, text} ->
        Enum.sum(
          for %{markers: %{"tokens" => tokens}} <- Gatehouse.OpenSpec.Tasks.parse(text),
              {n, _rest} <- [Integer.parse(tokens)],
              do: n
        )

      {:error, _reason} ->
        0
    end
  end

  defp approved_by(root, dir) do
    case Git.run(root, [
           "log",
           "--format=%(trailers:key=Approved-By,valueonly,separator=%x2C)",
           "--",
           dir
         ]) do
      {:ok, out} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.find_value(fn line ->
          case String.split(line, [",", " "], trim: true) do
            [who | _] -> key(String.downcase(who))
            [] -> nil
          end
        end)

      {:error, _} ->
        nil
    end
  end

  defp status_since(root, dir, status) do
    case Git.run(root, [
           "log",
           "-1",
           "--format=%cI",
           "-S",
           "status: #{status}",
           "--",
           Path.join(dir, ".openspec.yaml")
         ]) do
      {:ok, ""} -> nil
      {:ok, at} -> at
      {:error, _} -> nil
    end
  end

  defp holds(root, repo) do
    for hold <- Ash.read!(Hold, action: :active),
        hold.repo_root in [nil, root],
        do:
          {"loop.hold/#{hold.id}",
           %{
             "status" => "open",
             "repo" => repo,
             "target" => key(hold.target),
             "by" => key(hold.by),
             "lifts" => key(hold.lifts),
             "addressee" => addressee(hold.by),
             "since" => at(hold.inserted_at)
           }}
  end

  defp addressee(by) when by in ["person", nil], do: "person"
  defp addressee(_by), do: "orchestrator"

  defp items(root, repo) do
    for item <- Item |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!(),
        do:
          {"loop.item/#{item.id}",
           %{
             "status" => "open",
             "repo" => repo,
             "kind" => key(item.kind),
             "addressee" => key(item.addressee),
             "change" => key(item.change),
             "task" => key(item.task),
             "since" => at(item.inserted_at)
           }}
  end

  defp plans(root, repo) do
    addressed = Map.new(Inbox.rows(root), &{&1.key, &1.addressee})

    for item <- PlanItems.items(root), item.state in ["waiting", "overdue", "escalated"] do
      {"loop.plan/#{item.id}",
       %{
         "status" => "open",
         "repo" => repo,
         "due" => at(item.due),
         "target" => key(item.target),
         "state" => item.state,
         "addressee" => addressed["plan:" <> item.id] || "orchestrator",
         "since" => at(item.due)
       }}
    end
  end

  defp task_runs(root, repo) do
    TaskRun
    |> Ash.Query.filter(repo_root == ^root and state in [:running, :waiting])
    |> Ash.read!()
    |> Enum.map(fn run ->
      value = %{
        "repo" => repo,
        "change" => key(run.change),
        "task" => key(run.task),
        "model" => key(run.model),
        "since" => at(run.inserted_at)
      }

      case run.state do
        :running -> {"loop.task_run/#{run.id}", Map.put(value, "status", "running")}
        :waiting -> {"loop.ask/#{run.id}", Map.put(value, "status", "open")}
      end
    end)
  end

  defp slots(host, repo, opts) do
    limit = Keyword.get(opts, :slots, &Lagrange.Loop.Limits.limit/0)
    [{"loop.slots/#{key(host)}/#{repo}", %{"status" => "known", "slots" => limit.()}}]
  end

  defp land(root, repo) do
    %{lander: lander, queue: queue} = Land.status(root)

    queue
    |> Enum.with_index(1)
    |> Enum.map(fn {entry, position} ->
      landing = lander != nil and lander["branch"] == entry["branch"]

      {"land.entry/#{repo}/#{entry["branch"]}",
       %{
         "status" => if(landing, do: "landing", else: "queued"),
         "position" => position,
         "change" => key(entry["change"]),
         "branch" => key(entry["branch"]),
         "queued" => entry["queued"],
         "step" => if(landing, do: key(lander["step"])),
         "step_at" => if(landing, do: lander["heartbeat"])
       }}
    end)
  end

  defp medians(host, rows) do
    rows
    |> Enum.filter(&(&1["exit"] == 0))
    |> Enum.group_by(& &1["kind"], & &1["seconds"])
    |> Enum.map(fn {kind, seconds} ->
      last = seconds |> Enum.take(-@median_of) |> Enum.sort()

      {"seat.median/#{key(host)}/#{kind}",
       %{"status" => "known", "seconds" => Enum.at(last, div(length(last), 2))}}
    end)
  end

  defp spent(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "turn" and not is_nil(change))
    |> Ash.Query.select([:change, :data])
    |> Ash.read!()
    |> Enum.group_by(& &1.change, & &1.data)
    |> Map.new(fn {change, turns} ->
      {change,
       %{
         tokens:
           Enum.sum(
             for d <- turns, k <- ~w(input cache_creation cache_read output), do: number(d[k])
           ),
         usd: Float.round(Enum.sum(for d <- turns, do: number(d["cost_usd"])) * 1.0, 4)
       }}
    end)
  end

  defp number(n) when is_number(n), do: n
  defp number(_other), do: 0

  defp agent_runs(dir, repo) do
    for {id, since, run} <- fresh_runs(Path.join(dir, @agent_runs)) do
      {"agent.run/#{id}",
       %{
         "status" => "running",
         "repo" => repo,
         "kind" => key(run["kind"]),
         "session" => key(run["session"]),
         "since" => since
       }}
    end
  end

  defp gate_runs(dir, repo) do
    for {id, since, run} <- fresh_runs(Path.join(dir, @gate_runs)) do
      {"gate.run/#{id}",
       %{
         "status" => "running",
         "repo" => repo,
         "gate" => key(run["gate"]),
         "change" => key(run["change"]),
         "lane" => key(run["lane"]),
         "since" => since
       }}
    end
  end

  # The run files under `runs` younger than a day, as `{id, since, record}`.
  defp fresh_runs(runs) do
    now = DateTime.utc_now()

    for file <- Path.wildcard(Path.join(runs, "*.json")),
        {:ok, text} <- [File.read(file)],
        {:ok, %{"since" => since} = run} <- [JSON.decode(text)],
        {:ok, at, _offset} <- [DateTime.from_iso8601(to_string(since))],
        DateTime.diff(now, at) < @stale_s,
        do: {key(Path.basename(file, ".json")), since, run}
  end

  defp seat_runs(tickets, repo) do
    for %{"state" => state, "id" => id} = ticket <- tickets,
        state in ["running", "claimed"],
        is_binary(ticket["root"]) and Path.basename(ticket["root"]) == repo do
      micros = ticket["admitted"] || ticket["enqueued"]

      {"seat.run/#{key(to_string(id))}",
       %{
         "status" => "running",
         "repo" => repo,
         "kind" => key(Seat.ticket_kind(ticket)),
         "since" => if(is_integer(micros), do: at(DateTime.from_unix!(micros, :microsecond)))
       }}
    end
  end

  defp limits do
    for {account, windows} <- LimitHold.uses(),
        use = windows |> Map.values() |> Enum.max_by(&(&1["at"] || ""), fn -> %{} end),
        is_number(use["used"]) do
      {"account.limit/#{key(account)}",
       %{"status" => "known", "used" => use["used"], "window" => key(use["window"])}}
    end
  end

  defp key(nil), do: nil
  defp key(text), do: Events.key(to_string(text))

  defp at(nil), do: nil
  defp at(%DateTime{} = at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp read(path) do
    with {:ok, text} <- File.read(path),
         {:ok, %{} = map} <- JSON.decode(text) do
      map
    else
      _ -> %{}
    end
  end

  defp write(path, map), do: Gatehouse.AtomicFile.write!(path, JSON.encode!(map))
end
