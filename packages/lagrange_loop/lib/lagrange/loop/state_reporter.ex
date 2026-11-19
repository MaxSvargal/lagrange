defmodule Lagrange.Loop.StateReporter do
  @moduledoc """
  The loop's state on the wire (`observability/FR-022`): each minute one
  `state` event per subject whose value changed since the last report, in
  the events file the observe agent forwards, and one `closed` event for a
  subject gone since. Subjects: the open changes, the open holds, the
  parked asks, the open inbox items, the running task runs, the land queue
  entries, the loop's slots and the seat's median per run kind.
  """
  @moduledoc tier: :internal
  use GenServer

  require Ash.Query
  require Logger

  alias Gatehouse.Events
  alias Gatehouse.HeavyRun.Seat
  alias Gatehouse.OpenSpec.{Land, Roadmap}
  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Store.{Hold, Item, TaskRun}

  @interval_ms 60_000
  @median_of 5
  @file_name "state-reported.json"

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
  `slots:` the machine's limit of loops (default `Lagrange.Loop.Limits.limit/0`).
  """
  @spec report(Path.t(), keyword()) :: :ok
  def report(root, opts \\ []) do
    with path when is_binary(path) <- Events.path(root) do
      kept = Path.join(Path.dirname(path), @file_name)
      last = read(kept)
      now = subjects(root, last, opts)

      gone = for {subject, value} <- last, not Map.has_key?(now, subject), do: {subject, value}

      failed =
        for {subject, value} <- now,
            last[subject] != value,
            append(root, subject, value) != :ok,
            do: subject

      unclosed =
        for {subject, value} <- gone,
            closed(root, subject) != :ok,
            into: %{},
            do: {subject, value}

      write(kept, now |> Map.drop(failed) |> Map.merge(unclosed))
    end

    :ok
  end

  defp append(root, subject, value),
    do: Events.append(root, "state", value, source: "loop.state", extra: %{"subject" => subject})

  defp closed(root, subject), do: append(root, subject, %{"status" => "closed"})

  defp subjects(root, last, opts) do
    repo = repo(root)
    seat = Keyword.get(opts, :seat, &Seat.history/0)

    Map.new(
      changes(root, repo, last) ++
        holds(root, repo) ++
        items(root, repo) ++
        task_runs(root, repo) ++
        slots(repo, opts) ++
        land(root, repo) ++
        medians(seat.())
    )
  end

  defp repo(root),
    do: root |> Events.context() |> Map.get("repo") |> to_string() |> Path.basename()

  defp changes(root, repo, last) do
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
         "estimate" => estimate(root, dir),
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

  defp slots(repo, opts) do
    limit = Keyword.get(opts, :slots, &Lagrange.Loop.Limits.limit/0)
    [{"loop.slots/#{repo}", %{"status" => "known", "slots" => limit.()}}]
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
         "step" => if(landing, do: key(lander["step"])),
         "step_at" => if(landing, do: lander["heartbeat"])
       }}
    end)
  end

  defp medians(rows) do
    rows
    |> Enum.filter(&(&1["exit"] == 0))
    |> Enum.group_by(& &1["kind"], & &1["seconds"])
    |> Enum.map(fn {kind, seconds} ->
      last = seconds |> Enum.take(-@median_of) |> Enum.sort()

      {"seat.median/#{kind}",
       %{"status" => "known", "seconds" => Enum.at(last, div(length(last), 2))}}
    end)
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

  defp write(path, map) do
    temporary = "#{path}.#{System.pid()}.tmp"
    File.write!(temporary, JSON.encode!(map))
    File.rename!(temporary, path)
  end
end
