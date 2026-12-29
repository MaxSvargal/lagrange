defmodule Lagrange.Loop.Waste do
  @moduledoc """
  The nightly agent-waste pass (`coding-loop/FR-1667` to `coding-loop/FR-1669`):
  reads the loop accounts' session transcripts of the last day, keeps one `waste`
  event per session with its figures, change and task, prints the sessions that
  cost most, finds the sessions past a bound for the health pass, and opens or
  extends a draft change with Evidence when one command class grows week over week.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.{Event, TaskRun}
  alias Lagrange.Loop.Waste.Session

  @limits [
    waste_rounds: 100,
    waste_peak: 200_000,
    waste_polls: 20,
    waste_repeated_reads: 5,
    waste_class_bytes: 100_000,
    waste_growth: 1.5,
    waste_growth_bytes: 100_000,
    waste_growth_sessions: 5
  ]
  @day 86_400
  # How many of the sessions past a bound the alert names.
  @named 3

  @doc "The bounds of the checks, each overridable by `opts[:limits]`."
  @spec limits() :: keyword()
  def limits, do: @limits

  @doc """
  The figures of every transcript under `dir` (`ACCOUNT/.claude/projects/PROJECT/SESSION.jsonl`,
  as the accounts' homes lie) changed since `since`, each with its `account`;
  `accounts` limits the accounts read (every directory of `dir` for nil).
  Sessions with no model call are left out.
  """
  @spec scan(Path.t(), DateTime.t(), [String.t()] | nil) :: [map()]
  def scan(dir, since, accounts \\ nil) do
    for account <- accounts || list(dir),
        path <- Path.wildcard(Path.join([dir, account, ".claude", "projects", "*", "*.jsonl"])),
        {:ok, %{mtime: mtime}} <- [File.stat(path, time: :posix)],
        mtime >= DateTime.to_unix(since),
        {:ok, decoded} <- [lines(path)],
        row = Session.figures(decoded),
        row["rounds"] > 0 do
      Map.put(row, "account", account)
    end
  end

  defp list(dir) do
    case File.ls(dir) do
      {:ok, names} -> Enum.sort(names)
      _ -> []
    end
  end

  defp lines(path) do
    case File.read(path) do
      {:ok, text} ->
        {:ok,
         text
         |> String.split("\n", trim: true)
         |> Enum.flat_map(fn line ->
           case JSON.decode(line) do
             {:ok, %{} = map} -> [map]
             _ -> []
           end
         end)}

      {:error, reason} ->
        IO.puts(:stderr, "unread #{path}: #{:file.format_error(reason)}")
        :unread
    end
  end

  @doc """
  One `waste` event of `root`'s repository per row, its change and task read
  from the task run of its session, else the change from its branch; a session
  already recorded with the same rounds is skipped. The rows recorded.
  """
  @spec record(Path.t(), [map()]) :: [map()]
  def record(root, rows) do
    repo = Repository.name(root)
    runs = runs(Enum.map(rows, & &1["session"]))
    known = for e <- events(nil), into: MapSet.new(), do: {e.data["session"], e.data["rounds"]}

    for row <- rows, not MapSet.member?(known, {row["session"], row["rounds"]}) do
      run = runs[row["session"]]
      change = if run, do: run.change, else: row["change"]
      task = if run, do: run.task

      Ash.create!(
        Event,
        %{repo_root: repo, change: change, task: task, kind: "waste", data: row},
        action: :record
      )

      Map.merge(row, %{"change" => change, "task" => task})
    end
  end

  defp runs(sessions) do
    sessions = Enum.reject(sessions, &is_nil/1)

    TaskRun
    |> Ash.Query.filter(session_id in ^sessions)
    |> Ash.read!()
    |> Map.new(&{&1.session_id, &1})
  end

  # The `waste` events since `since` (every one for nil), newest last.
  defp events(since, kind \\ "waste") do
    Event
    |> Ash.Query.filter(kind == ^kind)
    |> then(fn q -> if since, do: Ash.Query.filter(q, inserted_at >= ^since), else: q end)
    |> Ash.Query.sort(seq: :asc)
    |> Ash.read!()
  end

  @doc """
  The sessions recorded since `since`, the newest row of each, with the change
  and task of its event, most weighted tokens first.
  """
  @spec rows(DateTime.t()) :: [map()]
  def rows(since) do
    since
    |> events()
    |> Enum.map(&Map.merge(&1.data, %{"change" => &1.change, "task" => &1.task}))
    |> Enum.reverse()
    |> Enum.uniq_by(& &1["session"])
    |> Enum.sort_by(&(-&1["weighted"]))
  end

  @doc "The first `n` of `rows` as the waste table's lines."
  @spec table([map()], pos_integer()) :: [String.t()]
  def table(rows, n \\ 10) do
    head =
      "session   change  task  rounds  peak  weighted  first edit  polls  rereads  top class (bytes)"

    lines =
      for r <- Enum.take(rows, n) do
        {class, bytes} = top_class(r)

        Enum.join(
          [
            String.slice(r["session"] || "-", 0, 8),
            r["change"] || "-",
            r["task"] || "-",
            r["rounds"],
            r["peak"],
            r["weighted"],
            r["before_first_edit"],
            r["polls"],
            r["repeated_reads"],
            "#{class} (#{bytes})"
          ],
          "  "
        )
      end

    [head | lines]
  end

  defp top_class(%{"classes" => classes}) when map_size(classes) > 0,
    do: classes |> Enum.map(fn {c, v} -> {c, v["bytes"]} end) |> Enum.max_by(&elem(&1, 1))

  defp top_class(_row), do: {"-", 0}

  @doc """
  The health findings (`coding-loop/FR-1668`): one `waste:sessions` for all
  sessions of the last day past a bound, with the count per bound and the
  costliest three, and one `waste:drafts` for all drafts the pass wrote in the
  last week. Options: `:now` and `:limits`.
  """
  @spec findings(keyword()) :: [map()]
  def findings(opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    limits = Keyword.merge(@limits, opts[:limits] || [])

    sessions =
      for r <- rows(DateTime.add(now, -@day)), passed = passed(r, limits), passed != [] do
        {r, passed}
      end

    drafts = now |> DateTime.add(-7 * @day) |> events("waste_draft") |> Enum.uniq_by(& &1.change)

    session_finding(sessions) ++ draft_finding(drafts)
  end

  defp session_finding([]), do: []

  defp session_finding(sessions) do
    counts =
      sessions
      |> Enum.flat_map(fn {_r, passed} -> passed |> Enum.map(&elem(&1, 0)) |> Enum.uniq() end)
      |> Enum.frequencies()
      |> Enum.sort_by(fn {name, n} -> {-n, name} end)
      |> Enum.map_join(", ", fn {name, n} -> "#{name} #{n}" end)

    [
      %{
        key: "waste:sessions",
        cause:
          "#{length(sessions)} sessions of the last day passed a bound (#{counts}); costliest: " <>
            (sessions |> Enum.take(@named) |> Enum.map_join("; ", &named/1)),
        evidence: "mix lagrange.loop metrics --waste",
        act:
          "read the sessions' classes in the waste table and cut the common cause in the prompt, tools or task size"
      }
    ]
  end

  defp named({r, passed}) do
    "session #{String.slice(r["session"], 0, 8)} of #{r["change"] || "no change"} " <>
      "#{if r["task"], do: "task #{r["task"]} "}passed #{Enum.map_join(passed, ", ", &elem(&1, 1))}"
  end

  defp draft_finding([]), do: []

  defp draft_finding(drafts) do
    classes =
      Enum.map_join(drafts, ", ", fn e ->
        "`#{e.data["class"]}` from #{e.data["previous"]} to #{e.data["this"]}"
      end)

    [
      %{
        key: "waste:drafts",
        cause: "agent output grew in bytes per session week over week: #{classes}",
        evidence: Enum.map_join(drafts, ", ", & &1.data["path"]),
        act: "move each draft into a lane, find the cause and write its requirement"
      }
    ]
  end

  # Each figure of `r` past its bound, as `{bound, text}`.
  defp passed(r, limits) do
    bounds = [
      {"rounds", :waste_rounds, "rounds"},
      {"peak", :waste_peak, "peak context"},
      {"polls", :waste_polls, "polls of its own files"},
      {"repeated_reads", :waste_repeated_reads, "repeated reads"}
    ]

    figures =
      for {field, limit, name} <- bounds,
          (r[field] || 0) > limits[limit],
          do: {name, "#{name} #{r[field]} over #{limits[limit]}"}

    classes =
      for {class, v} <- Enum.sort(r["classes"] || %{}),
          v["bytes"] > limits[:waste_class_bytes],
          do:
            {"output of one class",
             "#{class} output #{v["bytes"]} bytes over #{limits[:waste_class_bytes]}"}

    figures ++ classes
  end

  @doc """
  The command classes whose output bytes per session grew week over week
  (`coding-loop/FR-1669`): this week's mean at least `waste_growth` times the
  previous week's, this week's total over `waste_growth_bytes`, and each week
  with `waste_growth_sessions` sessions. Each `%{class, this, previous, sessions}`.
  """
  @spec grown(DateTime.t(), keyword()) :: [map()]
  def grown(now, limits \\ []) do
    limits = Keyword.merge(@limits, limits)
    week = DateTime.add(now, -7 * @day)
    all = rows(DateTime.add(now, -14 * @day))
    {this, previous} = Enum.split_with(all, &(ended(&1) >= DateTime.to_iso8601(week)))
    {a, b} = {per_class(this), per_class(previous)}

    if length(this) >= limits[:waste_growth_sessions] and
         length(previous) >= limits[:waste_growth_sessions] do
      for {class, total} <- Enum.sort(a),
          total > limits[:waste_growth_bytes],
          mean = div(total, length(this)),
          before = div(Map.get(b, class, 0), length(previous)),
          mean >= before * limits[:waste_growth],
          mean > before do
        top =
          this |> Enum.sort_by(&(-(get_in(&1, ["classes", class, "bytes"]) || 0))) |> Enum.take(3)

        %{class: class, this: mean, previous: before, sessions: Enum.map(top, & &1["session"])}
      end
    else
      []
    end
  end

  defp ended(r), do: r["ended_at"] || r["started_at"] || ""

  defp per_class(rows) do
    Enum.reduce(rows, %{}, fn r, acc ->
      Enum.reduce(r["classes"] || %{}, acc, fn {c, v}, acc ->
        Map.update(acc, c, v["bytes"], &(&1 + v["bytes"]))
      end)
    end)
  end

  @doc "The name of the draft change of a grown `class`."
  @spec draft_name(String.t()) :: String.t()
  def draft_name(class) do
    slug = class |> String.downcase() |> String.replace(~r/[^a-z0-9]+/, "-") |> String.trim("-")
    "cut-agent-waste-in-" <> slug
  end

  @doc """
  Opens the draft change of each grown class under `drafts` (a directory laid
  out as `openspec/changes`), or extends its design's Evidence with this week's
  figures; once per class and ISO week, each recorded as a `waste_draft` event
  of `root`'s repository. The names written.
  """
  @spec draft(Path.t(), Path.t(), [map()], DateTime.t()) :: [String.t()]
  def draft(root, drafts, grown, now) do
    repo = Repository.name(root)
    week = iso_week(now)
    done = for e <- events(nil, "waste_draft"), into: MapSet.new(), do: {e.change, e.data["week"]}

    for g <- grown, name = draft_name(g.class), not MapSet.member?(done, {name, week}) do
      dir = Path.join(drafts, name)
      line = evidence(g, week)

      open_or_extend(dir, line, now, why(g), "the agent-waste pass (`coding-loop/FR-1669`)")

      Ash.create!(
        Event,
        %{
          repo_root: repo,
          change: name,
          kind: "waste_draft",
          data: %{
            "class" => g.class,
            "this" => g.this,
            "previous" => g.previous,
            "week" => week,
            "path" => dir
          }
        },
        action: :record
      )

      name
    end
  end

  @doc "The ISO week of `now`, as `2026-W48`."
  @spec iso_week(DateTime.t()) :: String.t()
  def iso_week(now) do
    {year, week} = now |> DateTime.to_date() |> Date.to_erl() |> :calendar.iso_week_number()
    "#{year}-W#{String.pad_leading(Integer.to_string(week), 2, "0")}"
  end

  defp evidence(g, week) do
    sessions = Enum.map_join(g.sessions, ", ", &"`#{String.slice(&1, 0, 8)}`")

    "- #{week}: `#{g.class}` printed #{g.this} bytes per coder session, #{g.previous} the week before " <>
      "(the loop store's `waste` events, `mix lagrange.loop metrics --waste`); most in #{sessions}.\n"
  end

  @doc """
  Extends the Evidence of the draft change at `dir` with `line`, or opens it
  from `why` (its proposal's Why) and `by` (what opened it, named in its
  design), as a draft with one analysis task.
  """
  @spec open_or_extend(Path.t(), String.t(), DateTime.t(), String.t(), String.t()) :: :ok
  def open_or_extend(dir, line, now, why, by) do
    if File.dir?(dir),
      do: File.write!(Path.join(dir, "design.md"), line, [:append]),
      else: seed!(dir, why, by, line, now)
  end

  defp why(g) do
    """
    The nightly waste pass found that coder sessions printed #{g.this} bytes of
    `#{g.class}` output per session this week, #{g.previous} the week before
    (design Evidence). Output a session reads back is context every later
    round pays for.
    """
  end

  defp seed!(dir, why, by, line, now) do
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, ".openspec.yaml"), """
    schema: lagrange
    created: #{Date.to_iso8601(DateTime.to_date(now))}
    status: draft
    level: process
    depends_on: []
    blast_radius: contained
    autonomy: attended
    stream: runtime
    origin: agent
    """)

    File.write!(Path.join(dir, "proposal.md"), """
    ## Why

    #{why}
    ## What Changes

    - To be written once the cause is read from the sessions in design
      Evidence: a quieter tool, a prompt rule or a smaller task.
    """)

    File.write!(Path.join(dir, "design.md"), """
    ## Context

    Opened by #{by}; each week the evidence repeats it adds one line below.

    ## Evidence

    #{line}\
    """)

    File.write!(Path.join(dir, "tasks.md"), """
    ## 1. The cause

    - [ ] 1.1 Read the sessions in design Evidence and name what printed the output, then write the requirement and its tasks. {no-behavior: analysis first}
    """)
  end

  @doc """
  The nightly pass over `dir` (options `:accounts`, `:drafts`, `:now`, `:limits`):
  records the sessions changed in the last day and, when `drafts` is given,
  opens or extends the drafts of grown classes.
  """
  @spec run(Path.t(), Path.t(), keyword()) :: %{recorded: [map()], drafts: [String.t()]}
  def run(root, dir, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    recorded = record(root, scan(dir, DateTime.add(now, -@day), opts[:accounts]))

    drafts =
      if opts[:drafts],
        do: draft(root, opts[:drafts], grown(now, opts[:limits] || []), now),
        else: []

    %{recorded: recorded, drafts: drafts}
  end
end
