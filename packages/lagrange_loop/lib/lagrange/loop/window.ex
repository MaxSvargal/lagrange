defmodule Lagrange.Loop.Window do
  @moduledoc """
  The orchestrator's windows (`coding-loop/FR-753`, `coding-loop/FR-754`,
  `coding-loop/FR-757`). A window belongs to a person: `open/3` records a
  `window_opened` event, `check/3` answers whether the context the session
  reports has grown past `loop: [orchestrator: [window: [tokens:]]]`, and
  `close/3` computes the window's figures from the store, records a
  `window_closed` event and opens the next window, marked `reliability`
  when an objective was missed. `brief_lines/2` are the brief's lines.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{ClientHandoff, Git, Orchestrator}
  alias Lagrange.Loop.Store.{Event, Item, LedgerEntry}

  @parks ~w(waiting stalled refused)
  @note 280

  @type facts :: %{
          optional(:compacted) => boolean(),
          optional(:context_tokens) => non_neg_integer() | nil
        }

  @doc """
  Opens the next window of the person of `opts` in `root` at the reported
  `facts`, and returns its `window_opened` event. Options as
  `Lagrange.Loop.Orchestrator.put/5`, plus `:reliability`, the objectives
  the last window missed. A coder or the runner is refused.
  """
  @spec open(Path.t(), facts(), keyword()) :: {:ok, struct()} | {:error, String.t()}
  def open(root, facts, opts \\ []) do
    with :ok <- Orchestrator.client("window open") do
      {:ok, opened(root, facts, opts)}
    end
  end

  defp opened(root, facts, opts) do
    by = Orchestrator.by(opts)
    last = current(by.person)
    number = if last, do: last.data["number"] + 1, else: 1

    event =
      Ash.create!(
        Event,
        %{
          repo_root: root,
          kind: "window_opened",
          data: %{
            "person" => by.person,
            "surface" => by.surface,
            "session" => by.session,
            "number" => number,
            "tokens" => facts[:context_tokens] || 0,
            "runway" => runways(),
            "reliability" => Keyword.get(opts, :reliability, [])
          }
        },
        action: :record
      )

    mark(root, by.session, event)
    event
  end

  # The hook's window file beside the session's client file: the number and
  # the opening size, and the window's once-markers of an older window go.
  defp mark(root, session, event) do
    with path when is_binary(path) <- ClientHandoff.client_file(root, session) do
      File.mkdir_p!(Path.dirname(path))
      Enum.each(Path.wildcard(path <> ".window-due-*"), &File.rm/1)
      File.write!(path <> ".window", "#{event.data["number"]} #{event.data["tokens"]}\n")
    end
  end

  @doc "The person's open window: the latest `window_opened` event, or nil."
  @spec current(String.t()) :: struct() | nil
  def current(person) do
    Event
    |> Ash.Query.filter(kind == "window_opened" and data[:person] == ^person)
    |> Ash.Query.sort(inserted_at: :desc, seq: :desc)
    |> Ash.read_first!()
  end

  @doc """
  `{due, line}`: `:window` when the person has no open window, the session
  reports a compaction, or its context has grown by the setting since the
  window's opening size; `:none` otherwise or with the setting `nil`.
  """
  @spec check(Path.t(), facts(), keyword()) :: {:window | :none, String.t()}
  def check(root, facts, opts \\ []) do
    limit = Orchestrator.config(root, opts)[:orchestrator][:window][:tokens]
    window = current(Orchestrator.by(opts).person)
    tokens = facts[:context_tokens]

    cond do
      is_nil(limit) ->
        {:none, "due: none (window off)"}

      is_nil(window) ->
        {:window, "due: window: no open window"}

      facts[:compacted] == true ->
        {:window,
         "due: window: the session reports a compaction since window #{window.data["number"]} opened"}

      is_integer(tokens) and tokens - window.data["tokens"] >= limit ->
        {:window,
         "due: window: context grew #{tokens - window.data["tokens"]} tokens of #{limit} " <>
           "(#{window.data["tokens"]} to #{tokens})"}

      is_integer(tokens) ->
        {:none,
         "due: none (window #{window.data["number"]}, context grew #{tokens - window.data["tokens"]} tokens of #{limit})"}

      true ->
        {:none, "due: none (window #{window.data["number"]}, context unreported of #{limit})"}
    end
  end

  @doc """
  Closes the person's open window: its figures from its open to now, the
  objectives, a `window_closed` event with `note`, and the next window,
  opened at `facts`. Returns the printed lines. Options as `open/3`, plus
  `:base` and `:now`.
  """
  @spec close(Path.t(), String.t() | nil, facts(), keyword()) ::
          {:ok, [String.t()]} | {:error, String.t()}
  def close(root, note, facts, opts \\ []) do
    with :ok <- Orchestrator.client("window close"),
         :ok <- note!(note) do
      by = Orchestrator.by(opts)
      now = opts[:now] || DateTime.utc_now()
      config = Orchestrator.config(root, Keyword.take(opts, [:base]))
      window = current(by.person)
      from = if window, do: window.inserted_at, else: now
      previous = previous(by.person)
      figures = figures(root, by.person, {from, now}, window, previous)
      asleep = asleep(root, by.session)
      objectives = objectives(figures, config[:orchestrator][:objectives])
      missed = for {name, _, _, false} <- objectives, do: Atom.to_string(name)
      number = if window, do: window.data["number"], else: 0

      Ash.create!(
        Event,
        %{
          repo_root: root,
          kind: "window_closed",
          data: %{
            "person" => by.person,
            "session" => by.session,
            "number" => number,
            "note" => note,
            "from" => DateTime.to_iso8601(from),
            "figures" => Map.new(figures, fn {r, f} -> {r, Map.delete(f, :created)} end),
            "drafts" => Map.new(figures, fn {r, f} -> {r, f.created} end),
            "asleep" => asleep,
            "missed" => missed
          }
        },
        action: :record
      )

      next = opened(root, facts, Keyword.put(opts, :reliability, missed))

      {:ok,
       ["window #{number} closed: #{DateTime.to_iso8601(from)} to #{DateTime.to_iso8601(now)}"] ++
         Enum.flat_map(figures, &repository/1) ++
         ["asleep turns #{asleep}"] ++
         Enum.map(objectives, &objective/1) ++
         if(note, do: ["note: #{note}"], else: []) ++
         [opened_line(next)]}
    end
  end

  defp note!(note) when is_binary(note) and byte_size(note) > @note,
    do: {:error, "--note is #{String.length(note)} characters, over #{@note}"}

  defp note!(_), do: :ok

  @doc "The brief's lines for `person`: the open window and the last closed window's figures."
  @spec brief_lines(String.t()) :: [String.t()]
  def brief_lines(person) do
    open = current(person)
    closed = previous(person)

    [
      if(open, do: opened_line(open)),
      if(closed, do: closed_line(closed.data))
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp opened_line(event) do
    d = event.data

    mark =
      if d["reliability"] in [nil, []],
        do: "",
        else: ", reliability: #{Enum.join(d["reliability"], ", ")}"

    "window #{d["number"]} open since #{at(event.inserted_at)} at #{d["tokens"]} tokens#{mark}"
  end

  defp closed_line(d) do
    sum = fn key -> d["figures"] |> Map.values() |> Enum.map(&(&1[key] || 0)) |> Enum.sum() end

    plans = fn key ->
      d["figures"]
      |> Map.values()
      |> Enum.map(&get_in(&1, [:plans, key]))
      |> Enum.map(&(&1 || 0))
      |> Enum.sum()
    end

    missed = if d["missed"] in [nil, []], do: "", else: ", missed #{Enum.join(d["missed"], ", ")}"

    "window #{d["number"]} closed: landings #{sum.(:landings)}, reverted #{sum.(:reverted)}, " <>
      "sent back #{sum.(:sent_back)}, task commits #{sum.(:task_commits)}, " <>
      "plans #{plans.(:done)} done of #{plans.(:total)}, asleep #{d["asleep"]}#{missed}"
  end

  defp previous(person) do
    Event
    |> Ash.Query.filter(kind == "window_closed" and data[:person] == ^person)
    |> Ash.Query.sort(inserted_at: :desc, seq: :desc)
    |> Ash.read_first!()
    |> case do
      nil -> nil
      event -> %{event | data: atomize(event.data)}
    end
  end

  # Stored figures come back with string keys; the readers use atoms.
  defp atomize(data) do
    Map.update(data, "figures", %{}, fn figures ->
      Map.new(figures, fn {root, f} -> {root, atoms(f)} end)
    end)
  end

  defp atoms(map), do: Map.new(map, fn {k, v} -> {String.to_existing_atom(k), v} end)

  @doc """
  The figures of the window `{from, to}` per repository (`coding-loop/FR-754`,
  `coding-loop/FR-757`): a pure function of the store, the base trees for
  the drafts, and the two times.
  """
  @spec figures(Path.t(), String.t(), {DateTime.t(), DateTime.t()}, struct() | nil, map() | nil) ::
          [{Path.t(), map()}]
  def figures(root, person, {from, to}, window, previous) do
    events =
      Event
      |> Ash.Query.filter(inserted_at >= ^from and inserted_at <= ^to)
      |> Ash.read!()

    roots =
      events |> Enum.map(& &1.repo_root) |> Enum.concat([root]) |> Enum.uniq() |> Enum.sort()

    runway = if window, do: window.data["runway"] || %{}, else: %{}
    drafts = if previous, do: previous.data["drafts"] || %{}, else: %{}

    for r <- roots do
      mine = Enum.filter(events, &(&1.repo_root == r))
      {r, repo_figures(r, person, {from, to}, mine, runway[r], drafts[r] || [])}
    end
  end

  defp repo_figures(root, person, {from, to}, events, runway, drafts) do
    count = fn kind -> Enum.count(events, &(&1.kind == kind)) end
    history = history(root, from, to)
    decided = decided_ages(root, from, to)

    %{
      landings: count.("landed"),
      reverted: count.("revert_landed"),
      sent_back: Enum.count(events, &(&1.kind == "reviewed" and &1.data["verdict"] != "pass")),
      task_commits: count.("closed"),
      tasks_started: count.("task_started"),
      parks: parks(events),
      decided: length(decided),
      decided_age: median(decided),
      waiting: waiting(root, to),
      plans: plans(root, person, from, to),
      runway: runway,
      task_hours: task_hours(events, history),
      runway_low_minutes: runway_minutes(root, from, to),
      open_changes: open_changes(history, to),
      busy_lanes: busy_lanes(root, to),
      change_hours: change_hours(events, history),
      drafts: length(drafts),
      followed: Enum.count(drafts, &(status(root, &1) != "draft")),
      created: created(root, from, to)
    }
  end

  defp parks(events) do
    for e <- events,
        cause =
          (case e do
             %{kind: "verdict", data: %{"verdict" => v}} when v in @parks -> v
             %{kind: "finish_parked"} -> "finish"
             _ -> nil
           end),
        cause,
        reduce: %{} do
      acc -> Map.update(acc, cause, 1, &(&1 + 1))
    end
  end

  defp decided_ages(root, from, to) do
    Item
    |> Ash.Query.filter(
      repo_root == ^root and addressee == "orchestrator" and not is_nil(decided_at) and
        decided_at >= ^from and decided_at <= ^to
    )
    |> Ash.read!()
    |> Enum.map(&minutes(&1.inserted_at, &1.decided_at))
  end

  defp waiting(root, to) do
    ages =
      Item
      |> Ash.Query.filter(repo_root == ^root and addressee == "person" and inserted_at <= ^to)
      |> Ash.Query.filter(is_nil(closed_at) or closed_at > ^to)
      |> Ash.read!()
      |> Enum.map(&minutes(&1.inserted_at, to))

    %{count: length(ages), oldest: Enum.max(ages, fn -> nil end)}
  end

  defp plans(root, person, from, to) do
    entries =
      LedgerEntry
      |> Ash.Query.filter(
        repo_root == ^root and kind == "plan" and person == ^person and inserted_at >= ^from and
          inserted_at <= ^to
      )
      |> Ash.read!()

    %{done: Enum.count(entries, &(&1.state == "done")), total: length(entries)}
  end

  # The `task_started` and `landed` events of the 30 days before the close.
  defp history(root, from, to) do
    since = DateTime.add(from, -30 * 86_400, :second)

    Event
    |> Ash.Query.filter(
      repo_root == ^root and kind in ["task_started", "landed"] and inserted_at >= ^since and
        inserted_at <= ^to
    )
    |> Ash.Query.sort(inserted_at: :asc, seq: :asc)
    |> Ash.read!()
  end

  defp task_hours(events, history) do
    minutes =
      for %{kind: "closed"} = e <- events,
          started = started(history, e),
          do: minutes(started, e.inserted_at)

    Float.round(Enum.sum(minutes) / 60, 1)
  end

  defp started(history, closed) do
    history
    |> Enum.filter(
      &(&1.kind == "task_started" and &1.change == closed.change and
          &1.data["task"] == closed.data["task"] and
          DateTime.compare(&1.inserted_at, closed.inserted_at) != :gt)
    )
    |> List.last()
    |> case do
      nil -> nil
      e -> e.inserted_at
    end
  end

  defp open_changes(history, to) do
    landed = for %{kind: "landed", change: c} <- history, c, into: MapSet.new(), do: c

    history
    |> Enum.filter(
      &(&1.kind == "task_started" and is_binary(&1.change) and
          DateTime.compare(&1.inserted_at, to) != :gt)
    )
    |> Enum.map(& &1.change)
    |> Enum.uniq()
    |> Enum.count(&(not MapSet.member?(landed, &1)))
  end

  defp busy_lanes(root, to) do
    LedgerEntry
    |> Ash.Query.filter(repo_root == ^root and kind == "lane" and inserted_at <= ^to)
    |> Ash.Query.filter(is_nil(state) or state != "landed")
    |> Ash.count!()
  end

  defp change_hours(events, history) do
    for %{kind: "landed", change: change} = e <- events,
        change,
        first = Enum.find(history, &(&1.kind == "task_started" and &1.change == change)),
        do: minutes(first.inserted_at, e.inserted_at) / 60
  end

  defp runway_minutes(root, from, to) do
    Item
    |> Ash.Query.filter(repo_root == ^root and kind == "runway" and inserted_at <= ^to)
    |> Ash.Query.filter(is_nil(closed_at) or closed_at >= ^from)
    |> Ash.read!()
    |> Enum.map(fn item ->
      start = Enum.max([item.inserted_at, from], DateTime)
      stop = Enum.min([item.closed_at || to, to], DateTime)
      max(minutes(start, stop), 0)
    end)
    |> Enum.sum()
  end

  # The drafts a window created: the `.openspec.yaml` files its base added
  # between the two times.
  defp created(root, from, to) do
    args = [
      "log",
      "--since=#{DateTime.to_iso8601(from)}",
      "--until=#{DateTime.to_iso8601(to)}",
      "--diff-filter=A",
      "--name-only",
      "--format=",
      Gatehouse.Base.ref(root),
      "--",
      "openspec/changes/*/.openspec.yaml"
    ]

    case File.dir?(root) && Git.run(root, args) do
      {:ok, out} ->
        for line <- String.split(out, "\n", trim: true),
            [_, id] <- [Regex.run(~r{^openspec/changes/([^/]+)/\.openspec\.yaml$}, line)],
            id != "archive",
            status(root, id) == "draft",
            uniq: true,
            do: id

      _ ->
        []
    end
  end

  # A change's status on the base: its metadata's `status:`, `landed` once
  # archived, `withdrawn` once gone.
  defp status(root, id) do
    base = Gatehouse.Base.ref(root)

    with true <- File.dir?(root),
         {:ok, text} <- Git.run(root, ["show", "#{base}:openspec/changes/#{id}/.openspec.yaml"]),
         [_, status] <- Regex.run(~r/^status:\s*(\S+)/m, text) do
      status
    else
      _ ->
        case File.dir?(root) &&
               Git.run(root, ["ls-tree", "--name-only", base, "openspec/changes/archive/"]) do
          {:ok, out} -> if out =~ ~r/-#{Regex.escape(id)}$/m, do: "landed", else: "withdrawn"
          _ -> "withdrawn"
        end
    end
  end

  defp asleep(root, session) do
    with path when is_binary(path) <- ClientHandoff.client_file(root, session),
         {:ok, text} <- File.read(path <> ".asleep") do
      File.rm(path <> ".asleep")
      text |> String.split("\n", trim: true) |> length()
    else
      _ -> 0
    end
  end

  # Each objective with its target, the window's figure and whether it was
  # met; an unknown figure meets it.
  defp objectives(figures, settings) do
    values = Enum.map(figures, &elem(&1, 1))

    for {name, target} <- settings do
      figure =
        case name do
          :item_age_minutes -> values |> Enum.flat_map(&List.wrap(&1.decided_age)) |> median()
          :runway_low_minutes -> values |> Enum.map(& &1.runway_low_minutes) |> Enum.sum()
        end

      {name, target, figure, is_nil(figure) or figure <= target}
    end
  end

  defp objective({name, target, figure, met}),
    do:
      "objective #{name}: #{figure || "unknown"} of #{target}, #{if met, do: "met", else: "not met"}"

  defp repository({root, f}) do
    parks =
      if f.parks == %{},
        do: "none",
        else: f.parks |> Enum.sort() |> Enum.map_join(", ", fn {cause, n} -> "#{cause} #{n}" end)

    [
      "repository #{root}:",
      "  landings #{f.landings}, reverted #{f.reverted}, sent back #{f.sent_back}",
      "  task commits #{f.task_commits}, tasks started #{f.tasks_started}",
      "  parks: #{parks}",
      "  orchestrator items decided #{f.decided}, median age #{known(f.decided_age, " minutes")}",
      "  person items waiting #{f.waiting.count}, oldest #{known(f.waiting.oldest, " minutes")}",
      "  plans #{f.plans.done} done of #{f.plans.total}",
      "  runway at open #{known(f.runway, " hours")}, task-hours closed #{f.task_hours}",
      "  open changes #{f.open_changes}, busy lanes #{f.busy_lanes}, median change hours #{known(round1(median(f.change_hours)), "")}",
      "  drafts followed up #{f.followed} of #{f.drafts}"
    ]
  end

  defp known(nil, _unit), do: "unknown"
  defp known(value, unit), do: "#{value}#{unit}"

  defp round1(nil), do: nil
  defp round1(value), do: Float.round(value / 1, 1)

  defp median([]), do: nil

  defp median(values) do
    sorted = Enum.sort(values)
    n = length(sorted)
    mid = div(n, 2)

    if rem(n, 2) == 1,
      do: Enum.at(sorted, mid),
      else: (Enum.at(sorted, mid - 1) + Enum.at(sorted, mid)) / 2
  end

  defp minutes(a, b), do: div(DateTime.diff(b, a, :second), 60)

  defp at(time), do: time |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  # Each repository's runway as the watch last recorded it.
  defp runways do
    Event
    |> Ash.Query.filter(kind == "runway")
    |> Ash.Query.sort(inserted_at: :asc, seq: :asc)
    |> Ash.read!()
    |> Map.new(&{&1.repo_root, &1.data["hours"]})
  end
end
