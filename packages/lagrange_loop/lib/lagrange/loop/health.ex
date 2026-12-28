defmodule Lagrange.Loop.Health do
  @moduledoc """
  The watch's health items: a tick idle with work keeps one `stall` item
  for the orchestrator and says so once (`coding-loop/FR-272`), and a base
  red too long keeps one `red_base` item (`coding-loop/FR-274`), and a
  base over a dependency-chain ceiling keeps one `chains` item
  (`coding-loop/FR-493`), and a host idle while prioritized work waits on
  asks keeps one `host_idle` item (`coding-loop/FR-431`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Causes, Git, Inbox, Limits, Status}
  alias Lagrange.Loop.Store.Event

  @doc """
  Opens, once per loop host, the alert of class `empty_turn`
  (`coding-loop/FR-2048`): a run parked because the agent did not run twice;
  `said` is its `harness_fault` data. `:new` or `:open`.
  """
  @spec empty_turn(Path.t(), keyword() | nil, map()) :: :new | :open
  def empty_turn(root, config, said) do
    {:ok, host} = :inet.gethostname()
    cause = said["cause"] || turn_cause(said["error"])

    Inbox.alert(root, config, %{
      kind: "alert",
      addressee: "orchestrator",
      reason:
        "host #{host}, class empty_turn, cause #{cause}: the agent did not run in a resumed " <>
          "and a fresh session (session #{said["session"] || "none"}, account " <>
          "#{said["account"] || "default"}, last error: #{said["error"] || "none"})",
      key: "empty_turn:#{host}:#{cause}",
      data: Map.put(said, "cause", cause)
    })
  end

  # `coding-loop/FR-10152`: the first that matches names why a turn could not start.
  @causes [
    {"sudo_refused", ~r/sudo: |a password is required|not allowed to execute|lagrange-as:/i},
    {"not_signed_in", ~r/not signed in|invalid api key|oauth token|\b401\b/i},
    {"git_ownership", ~r/dubious ownership|safe\.directory/i},
    {"disk_full", ~r/no space left|ENOSPC|quota exceeded/i},
    {"docker", ~r/docker\.sock|docker daemon|docker API/i},
    {"deps",
     ~r/errors on dependencies|lock mismatch|dependency is out of date|unchecked dependencies|could not find dependency/i},
    {"build_lock", ~r/waiting for lock on the build directory/i},
    {"permission",
     ~r/permission denied|not owner|EACCES|read-only file system|operation not permitted/i},
    {"missing_path", ~r/no such file or directory|command not found|ENOENT|not found/i}
  ]

  @doc """
  The cause class of an agent turn that did not start, read from its last error
  line (`coding-loop/FR-10152`): one of `sudo_refused`, `not_signed_in`,
  `git_ownership`, `disk_full`, `docker`, `deps`, `build_lock`, `permission`,
  `missing_path`, `no_error` (no line at all) or `unknown`.
  """
  @spec turn_cause(String.t() | nil) :: String.t()
  def turn_cause(error) when is_binary(error) and error != "" do
    Enum.find_value(@causes, "unknown", fn {cause, pattern} -> error =~ pattern && cause end)
  end

  def turn_cause(_error), do: "no_error"

  @doc """
  Opens or closes the `stall` item of `root` after a tick: `tick` holds
  the tick's `:start`, `:plan`, `:waiting` and `:live`, `:now`, and `:red`,
  the red base as `red/3` gives it.
  """
  @spec stall(Path.t(), map(), keyword()) :: :stalled | :moving
  def stall(root, tick, config) do
    minutes = config[:health][:stall_minutes]
    since = minutes && idle?(tick) && since(root)

    if since && DateTime.diff(tick.now, since) >= minutes * 60 do
      at = since |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      key = "stall:idle"
      waits = Enum.map(tick.waiting, fn {change, reason} -> "#{change}: #{reason}" end)

      attrs = %{
        kind: "stall",
        addressee: "orchestrator",
        reason:
          "the loop is idle with work since #{at}; #{length(waits)} changes wait:\n" <>
            Enum.join(waits, "\n") <> if(tick[:red], do: "\n" <> tick.red, else: ""),
        key: key,
        data: %{"since" => at, "waiting" => waits}
      }

      if Inbox.alert(root, config, attrs) == :new,
        do:
          IO.puts(
            :stderr,
            "warning: the loop is idle with work since #{at}: #{length(waits)} changes wait" <>
              reasons(tick.waiting)
          )

      Inbox.close(root, "stall:2")
      :stalled
    else
      Inbox.close(root, "stall:idle")
      Inbox.close(root, "stall:2")
      :moving
    end
  end

  @top_reasons 10

  # `coding-loop/FR-10009`: one line per reason, the most frequent first, each
  # with its count and the first changes it holds.
  defp reasons(waiting) do
    groups =
      waiting
      |> Enum.group_by(&(elem(&1, 1) || "no reason recorded"), &elem(&1, 0))
      |> Enum.sort_by(fn {reason, changes} -> {-length(changes), reason} end)

    lines =
      for {reason, changes} <- Enum.take(groups, @top_reasons) do
        more = if length(changes) > 3, do: " and #{length(changes) - 3} more", else: ""
        "\n  #{length(changes)} #{reason}: #{Enum.join(Enum.take(changes, 3), ", ")}#{more}"
      end

    rest = length(groups) - @top_reasons
    Enum.join(lines) <> if(rest > 0, do: "\n  and #{rest} more reasons", else: "")
  end

  @doc """
  Keeps one `host_idle` item for the orchestrator while the host's use is
  below `idle_use` and an approved, prioritized change has waited on an ask
  for `parked_minutes` or longer, and closes it at the first other tick
  (`coding-loop/FR-431`). `tick` holds the tick's `:rows`, `:now`, `:flight`
  (the runs in flight) and `:limit`; `opts` the `:load` and `:cores` read
  instead of the host's. `:idle` or `:busy`.
  """
  @spec host_idle(Path.t(), map(), keyword(), keyword()) :: :idle | :busy
  def host_idle(root, tick, config, opts \\ []) do
    minutes = config[:health][:parked_minutes]
    key = "host_idle:" <> root
    parked = if minutes, do: parked(root, tick), else: %{}

    if parked != %{} and
         DateTime.diff(tick.now, parked |> Map.values() |> Enum.min(DateTime)) >= minutes * 60 and
         usage(tick, opts) < config[:health][:idle_use] do
      open_idle(root, key, map_size(parked), tick, config)
      :idle
    else
      Inbox.close(root, "host_idle:")
      :busy
    end
  end

  # The approved, prioritized changes with a run that waits on an answer, each
  # with the time of its oldest waiting ask.
  defp parked(root, tick) do
    held = for r <- tick.rows, r.status == "approved", is_integer(r.priority), do: r.id
    runs = Enum.filter(Causes.open(root), &(&1.change in held))
    asked = if runs == [], do: %{}, else: asked(root)

    Enum.reduce(runs, %{}, fn run, acc ->
      at = Map.get(asked, run.id, run.inserted_at)
      Map.update(acc, run.change, at, &Enum.min([&1, at], DateTime))
    end)
  end

  # When each run last parked on an ask, by its newest `waiting` verdict.
  defp asked(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      kind == "verdict" and not is_nil(task_run_id) and
        fragment("?->>'verdict'", data) == "waiting"
    )
    |> Ash.read!()
    |> Map.new(&{&1.task_run_id, &1.inserted_at})
  end

  defp usage(tick, opts) do
    cores = opts[:cores] || Gatehouse.HeavyRun.Seat.load_cpus()
    load = Keyword.get_lazy(opts, :load, &Limits.load/0)
    if is_nil(load), do: unread()
    max((load || 0) / cores, tick.flight / tick.limit)
  end

  # Once per watch process: the process that ticks.
  defp unread do
    if not Process.get({__MODULE__, :load_unread}, false) do
      Process.put({__MODULE__, :load_unread}, true)

      IO.puts(
        :stderr,
        "warning: the host's load average cannot be read; only its live loops count as its use"
      )
    end
  end

  defp open_idle(root, key, count, tick, config) do
    names = Enum.map(tick.rows, & &1.id)

    {reason, data} =
      case Causes.all(root, names) do
        [] ->
          {"host idle: #{count} changes parked on asks", %{"changes" => count}}

        [top | _] ->
          asks = length(top.open)
          shape = shape(top.shape)

          data =
            %{"changes" => count, "cause" => top.id, "shape" => top.shape, "asks" => asks}
            |> Map.merge(if r = top.recommended, do: %{"recommended" => r}, else: %{})

          {"host idle: #{count} changes parked on asks, top cause #{top.id} #{shape} (#{asks} asks)",
           data}
      end

    Inbox.alert(root, config, %{
      kind: "host_idle",
      addressee: "orchestrator",
      reason: reason,
      evidence: "mix lagrange.loop inbox",
      key: key,
      data: data
    })

    Inbox.revise(root, key, reason, data)
  end

  # `shape` on one line, cut at 80 bytes on a character boundary.
  defp shape(text) do
    line = text |> String.split() |> Enum.join(" ")
    if byte_size(line) <= 80, do: line, else: whole(binary_part(line, 0, 80))
  end

  defp whole(bytes),
    do:
      if(String.valid?(bytes),
        do: bytes,
        else: whole(binary_part(bytes, 0, byte_size(bytes) - 1))
      )

  @doc """
  Records the base of `root` turning red or green, keeps the `red_base`
  item while it has been red `red_minutes` or longer at `tick.now`, and
  returns the red base as one line, or `nil`. `tick` holds `:now` and
  `:commit`, the base head.
  """
  @spec red(Path.t(), map(), keyword()) :: String.t() | nil
  def red(root, tick, config) do
    last =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["base_red", "base_green"])
      |> Ash.read!()
      |> List.last()

    case {Status.red_main(root), last} do
      {nil, %{kind: "base_red"}} ->
        record(root, "base_green", %{})
        Inbox.close(root, "red:")
        nil

      {nil, _} ->
        nil

      {_marker, %{kind: "base_red"} = red} ->
        open_red(root, red, tick, config)

      {marker, _} ->
        [sha | why] = String.split(marker, " ", parts: 2)
        red = record(root, "base_red", %{"sha" => sha, "why" => Enum.join(why)})
        open_red(root, red, tick, config)
    end
  end

  defp open_red(root, red, tick, config) do
    at = red.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    %{"sha" => sha, "why" => why} = red.data

    behind =
      case Git.run(root, ["rev-list", "--count", "refs/remotes/origin/green.." <> tick.commit]) do
        {:ok, n} -> "; green is #{String.trim(n)} commits behind the base"
        _ -> ""
      end

    line = "the base is red at #{sha} since #{at}: #{why}#{behind}"
    minutes = config[:health][:red_minutes]

    if minutes && DateTime.diff(tick.now, red.inserted_at) >= minutes * 60 do
      Inbox.alert(root, config, %{
        kind: "red_base",
        addressee: "orchestrator",
        reason: line,
        key: "red:" <> sha,
        data: %{"sha" => sha, "since" => at, "why" => why}
      })
    end

    line
  end

  @doc """
  Keeps one `chains` item for the orchestrator while the waiting share or
  the longest chain of the base checkout `view` is above its ceiling,
  naming each such figure and the chain's first change, and closes it at
  the first tick with both at or under (`coding-loop/FR-493`). The reason,
  or `nil`.
  """
  @spec chains(Path.t(), Path.t(), keyword() | nil, keyword(), map() | nil) :: String.t() | nil
  def chains(root, view, settings, config, roadmap \\ nil) do
    figures = Status.chains(view, settings, roadmap)

    case Status.over_ceilings(figures) do
      [] ->
        Inbox.close(root, "chains:")
        nil

      over ->
        %{"from" => from, "to" => to} = figures["longest_chain"]

        reason =
          Enum.join(over, " and ") <>
            "; the longest chain runs from #{from} to #{to}; land or cut its edges first"

        Inbox.alert(root, config, %{
          kind: "chains",
          addressee: "orchestrator",
          reason: reason,
          evidence: "mix gatehouse.openspec.roadmap --chains",
          key: "chains:ceiling",
          data: figures
        })

        Inbox.revise(root, "chains:ceiling", reason)
        reason
    end
  end

  defp record(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)

  defp idle?(tick),
    do: tick.start == [] and tick.plan == [] and tick.live == [] and tick.waiting != []

  defp since(root) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["watch_started", "loop_ended"])
      |> Ash.read!()
      |> Enum.map(& &1.inserted_at)

    waits = for i <- Inbox.items(root), i.kind == "wait", do: i.inserted_at
    waits = if waits == [], do: [], else: [Enum.min(waits, DateTime)]

    case events ++ waits do
      [] -> nil
      times -> Enum.max(times, DateTime)
    end
  end
end
