defmodule Lagrange.Loop.TrainReview do
  @moduledoc """
  The review of what landed on main (`coding-loop/FR-12247`), whoever landed it.
  `lagrange/train-reviewed` under the common git directory names the last
  reviewed tip. A watch tick whose main moved past it starts one review of
  the range between them (`tick/3`), at most one a day, and no landing waits on it. `run/2` is that
  review: a read-only session on the reviewer entry of the critical radius over
  the first-parent landings no `batch_reviewed` event covers, one session per part
  when the diff is larger than one prompt. Each blocking finding on
  money, stock, access or tenant isolation goes to one fix run of a generated
  critical change (`Lagrange.Loop.MainRepair.start/3`), every other blocking one to
  one inbox item, and one `train_reviewed` event records it all.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Finish, Git, Inbox, MainRepair, Prompt, Reviewer, Room, Settle, Warm}
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.{Event, Loop}

  @guarded ~w(money stock access tenant)
  @part_bytes 120_000
  @parts 8
  @tries 2
  @retry_s 900
  @every_s 86_400
  @subjects 40
  @lib ~r{^(?:.*/)?lib/[^/]+}

  @type range :: %{from: String.t(), to: String.t(), segments: [{String.t(), String.t()}]}

  @doc """
  The watch's step at main's `commit`. Options: `:start` (`fn root -> :ok |
  {:error, reason} end`, the review's start; none reviews nothing), `:now` and the
  options of `Lagrange.Loop.Room.check/1`. The first tick records the tip as the
  start. A range that holds no code to review moves the mark with no session.
  """
  @spec tick(Path.t(), String.t(), keyword()) ::
          :off | :current | :running | {:started, range()} | {:waiting, String.t()}
  def tick(root, commit, opts \\ []) do
    last = last(root)

    cond do
      opts[:start] in [nil, false] ->
        :off

      last == nil ->
        mark(root, commit)
        :current

      last == commit ->
        :current

      Warm.held?(lock(root)) ->
        :running

      true ->
        due(root, range(root, last, commit), opts)
    end
  end

  defp due(_root, %{from: same, to: same}, _opts),
    do: {:waiting, "the loop still reviews the batch it landed"}

  defp due(root, range, opts) do
    with [_ | _] <- paths_read(root, range),
         nil <- cooling(root, range.from, opts[:now] || DateTime.utc_now()),
         nil <- daily(root, opts[:now] || DateTime.utc_now()),
         :ok <- Room.check(Keyword.take(opts, [:load_reader, :reading])),
         :ok <- opts[:start].(root) do
      {:started, range}
    else
      [] ->
        settle(root, range, "none", %{})
        :current

      {:wait, reason} ->
        {:waiting, reason}

      {:error, reason} ->
        {:waiting, reason}
    end
  end

  @doc """
  Reviews the landings since the last reviewed tip up to `:to` (default the
  commit of `:base`, default `main`). Options: `:dir` (the directory of the review's
  worktree), `:config`, `:agent`, `:agent_opts`, `:pool`, `:machine`, `:seats`,
  `:load_reader` and `:fix` (`fn root, request -> {:ok, change} | {:error, reason}
  end`, the start of a fix run). The recorded event's data, `:busy` while another
  review of the repository runs, `:current` with nothing to review, or `{:failed,
  reason}` when no session gave a verdict: the range is reviewed again, and
  after #{@tries} failures opens one inbox item instead.
  """
  @spec run(Path.t(), keyword()) :: {:reviewed, map()} | :busy | :current | {:failed, String.t()}
  def run(root, opts) do
    File.mkdir_p!(Path.dirname(lock(root)))

    with :ok <- Warm.take_lock(lock(root)) do
      try do
        to = opts[:to] || Git.commit(root, opts[:base] || "main")
        range = range(root, last(root) || to, to)
        entries = entries(root, range)

        cond do
          entries == [] ->
            :current

          tries(root, range.from) >= @tries ->
            {:reviewed, give_up(root, range, "the review ended with no verdict", entries, %{})}

          true ->
            record(root, "train_review_started", %{"from" => range.from, "to" => range.to})
            review(root, range, entries, opts)
        end
      after
        Warm.release_lock(lock(root))
      end
    end
  end

  defp review(root, range, entries, opts) do
    {parts, beyond} = entries |> parts() |> Enum.split(@parts)

    verdicts =
      in_worktree(root, range.to, opts[:dir], fn worktree ->
        for part <- parts, do: {part, session(worktree, root, range, part, opts)}
      end)

    {read, failed} = Enum.split_with(verdicts, fn {_, v} -> v.verdict in [:pass, :block] end)
    data = %{"tokens" => tokens(verdicts), "sessions" => length(verdicts)}
    unread = paths(beyond) ++ cut(parts) ++ paths(Enum.map(failed, &elem(&1, 0)))

    case {read, failed} do
      {[], [{_, v} | _]} ->
        failed(root, range, v, entries, data)

      _ ->
        verdicts = Enum.map(read, &elem(&1, 1))
        findings = routed(root, range, Enum.flat_map(verdicts, & &1.findings), opts)

        {:reviewed,
         settle(
           root,
           range,
           if(Enum.any?(findings, & &1["blocking"]), do: "block", else: "pass"),
           Map.merge(data, %{
             "model" => hd(verdicts).model,
             "findings" => findings,
             "unread" => Enum.uniq(unread ++ Enum.flat_map(verdicts, &(&1[:unread] || [])))
           })
         )}
    end
  end

  defp session(worktree, root, range, part, opts) do
    v =
      Reviewer.review(
        worktree,
        prompt(worktree, range, part),
        opts
        |> Keyword.take([:config, :agent, :agent_opts, :pool, :machine, :seats, :load_reader])
        |> Map.new()
        |> Map.merge(%{radius: :critical, role: :reviewer})
      )

    Enum.each(v.turns, &record(root, "turn", &1))
    v
  end

  defp failed(root, range, v, entries, data) do
    why = v[:error] || "the reviewer gave no verdict"
    limited = Settle.limited?(why)

    record(root, "train_review_failed", %{
      "from" => range.from,
      "to" => range.to,
      "error" => why,
      "limited" => limited
    })

    if limited or tries(root, range.from) < @tries,
      do: {:failed, why},
      else: {:reviewed, give_up(root, range, why, entries, data)}
  end

  defp give_up(root, range, why, entries, data) do
    unread = paths([entries])
    key = "train-review:#{short(range.to)}:failed"
    text = "main #{span(range)} stays unreviewed after #{@tries} tries: #{why}"
    item(root, key, text, span(range), %{"unread" => unread})
    settle(root, range, "unknown", Map.merge(data, %{"unread" => unread, "item" => key}))
  end

  # A fix run takes the guarded findings together, one task each; the others are items.
  defp routed(root, range, findings, opts) do
    {fix, rest} =
      findings
      |> Enum.with_index(1)
      |> Enum.split_with(fn {f, _} -> f.blocking and guarded?(f) end)

    started =
      if fix != [] do
        request = %{
          sha: range.to,
          base: opts[:base] || "main",
          change: "repair-train-#{short(range.to)}",
          why: "repair what the review of main #{span(range)} found",
          rule: "coding-loop/FR-12247",
          findings: Enum.map(fix, &elem(&1, 0))
        }

        (opts[:fix] || (&MainRepair.start(&1, &2, fn r -> files(r) end))).(root, request)
      end

    (Enum.map(fix, fn {f, n} -> {f, n, fixed(root, range, f, n, started)} end) ++
       Enum.map(rest, fn {f, n} -> {f, n, noted(root, range, f, n)} end))
    |> Enum.sort_by(&elem(&1, 1))
    |> Enum.map(fn {f, _, became} ->
      %{
        "at" => Enum.join(Enum.reject([f.file, f.line], &is_nil/1), ":"),
        "text" => Finish.place(f),
        "area" => f[:area],
        "severity" => f[:severity],
        "input" => f[:input],
        "blocking" => f.blocking,
        "became" => became
      }
    end)
  end

  defp guarded?(f), do: f[:area] in @guarded

  defp fixed(_root, _range, _f, _n, {:ok, change}), do: "fix run #{change}"

  defp fixed(root, range, f, n, {:error, reason}),
    do: blocking(root, range, f, n, "; its fix run did not start: #{reason}")

  defp noted(root, range, %{blocking: true} = f, n), do: blocking(root, range, f, n, "")
  defp noted(_root, _range, _f, _n), do: "recorded"

  defp blocking(root, range, f, n, why) do
    key = "train-review:#{short(range.to)}:#{n}"
    text = "the review of main #{span(range)} found: #{described(f)}#{why}"
    item(root, key, text, span(range), %{"to" => range.to})
    "inbox item #{key}"
  end

  defp item(root, key, reason, evidence, data) do
    Inbox.open(root, %{
      kind: "review",
      addressee: "orchestrator",
      key: key,
      reason: reason,
      evidence: evidence,
      data: data
    })
  end

  defp described(f), do: Finish.place(f) <> if(f[:input], do: " (input: #{f.input})", else: "")

  @doc """
  Why the fix run `change` has nothing left to repair at `base` (`coding-loop/FR-12305`): the line
  of each of its findings stands nowhere there. `nil` for a change that landed a task, a finding with
  no line and any other change.
  """
  @spec stale(Path.t(), String.t(), String.t()) :: String.t() | nil
  def stale(root, "repair-train-" <> short = change, base) do
    with %{"to" => to, "findings" => findings} <- reviewed(root, short),
         [_ | _] = places <-
           for(%{"became" => "fix run " <> ^change} = f <- findings, do: f["at"]),
         false <- landed?(root, change),
         true <- Enum.all?(places, &gone?(root, to, base, &1)) do
      "what #{change} repairs no longer stands at #{base}: #{Enum.join(places, ", ")}"
    else
      _ -> nil
    end
  end

  def stale(_root, _change, _base), do: nil

  defp reviewed(root, short) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      kind == "train_reviewed" and fragment("starts_with(?->>'to', ?)", data, ^short)
    )
    |> Ash.Query.sort([seq: :desc], prepend?: true)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
    |> then(&(&1 && &1.data))
  end

  defp landed?(root, change) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "task_landed" and change == ^change)
    |> Ash.exists?()
  end

  defp gone?(root, to, base, at) do
    with [_, file, line] <- Regex.run(~r/^(.+):(\d+)$/, at),
         {:ok, body} <- Git.run(root, ["show", "#{to}:#{file}"], trim: false),
         text when text not in [nil, ""] <-
           body |> String.split("\n") |> Enum.at(String.to_integer(line) - 1) |> trimmed(),
         {:error, {1, _}} <- Git.run(root, ["grep", "-q", "-F", "-e", text, base]) do
      true
    else
      _ -> false
    end
  end

  defp trimmed(nil), do: nil
  defp trimmed(text), do: String.trim(text)

  @doc "The files of the generated fix change of `request`, one task per finding, by path."
  @spec files(map()) :: %{String.t() => String.t()}
  def files(request) do
    dir = "openspec/changes/" <> request.change

    tasks =
      request.findings
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {f, n} ->
        # A brace in the reviewer's text would read as a task marker.
        text =
          f |> described() |> String.split() |> Enum.join(" ") |> String.replace(~r/[{}]/, "|")

        "- [ ] 1.#{n} Write the failing test of this finding, then fix its cause: " <> text
      end)

    %{
      (dir <> "/.openspec.yaml") => MainRepair.metadata(request, "critical"),
      (dir <> "/proposal.md") =>
        "## Why\n\nThe review of main at `#{request.sha}` found defects in what landed " <>
          "(`coding-loop/FR-12247`).\n\n## What Changes\n\n" <>
          "- Fix forward each finding below and change nothing else; never revert a landing.\n\n" <>
          "## Findings\n\n" <>
          Enum.map_join(request.findings, "\n", &("- " <> described(&1))) <> "\n",
      (dir <> "/tasks.md") => "## 1. Repair\n\n" <> tasks <> "\n"
    }
  end

  defp settle(root, range, verdict, data) do
    data =
      Map.merge(
        %{
          "from" => range.from,
          "to" => range.to,
          "verdict" => verdict,
          "findings" => [],
          "unread" => []
        },
        data
      )

    record(root, "train_reviewed", data)
    mark(root, range.to)
    data
  end

  # The range from `last` to the newest first-parent landing the loop is not still reviewing,
  # as the runs of landings its own batch reviews do not cover.
  defp range(root, last, tip) do
    commits =
      root
      |> Git.run!(["rev-list", "--first-parent", "--reverse", "#{last}..#{tip}"])
      |> String.split("\n", trim: true)

    {covered, pending} = batches(root, commits)
    commits = Enum.take_while(commits, &(&1 not in pending))

    segments =
      [last | commits]
      |> Enum.zip(commits)
      |> Enum.chunk_by(fn {_, commit} -> commit in covered end)
      |> Enum.reject(fn [{_, commit} | _] -> commit in covered end)
      |> Enum.map(fn run -> {elem(hd(run), 0), elem(List.last(run), 1)} end)

    %{from: last, to: List.last(commits) || last, segments: segments}
  end

  defp batches(root, commits) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind in ["task_landed", "batch_reviewed"] and
          fragment("?->>'merge' = ANY(?)", data, ^commits)
      )
      |> Ash.read!()

    {reviewed, landed} = Enum.split_with(events, &(&1.kind == "batch_reviewed"))
    covered = for e <- reviewed, e.data["verdict"] in ["pass", "block"], do: e.data["merge"]
    seen = Enum.map(reviewed, & &1.data["merge"])
    waiting = Enum.reject(landed, &(&1.data["merge"] in seen))
    live = live(Enum.map(waiting, & &1.loop_id))
    {covered, for(e <- waiting, e.loop_id in live, do: e.data["merge"])}
  end

  defp live([]), do: []

  defp live(ids),
    do:
      Loop |> Ash.Query.filter(id in ^ids and is_nil(outcome)) |> Ash.read!() |> Enum.map(& &1.id)

  # Each changed file of the range with its diff, the repository's generated files and prose left
  # out: library code first, by top directory.
  defp entries(root, range) do
    left_out = left_out(root)

    for {from, to} <- range.segments,
        {path, diff} <- diffs(root, from, to),
        not Regex.match?(left_out, path) do
      %{path: path, diff: diff, top: top(path)}
    end
    |> Enum.sort_by(&{&1.top == "", &1.top, &1.path})
  end

  # What `entries/2` would read, by name: a tick asks only whether there is any.
  defp paths_read(root, range) do
    left_out = left_out(root)

    for {from, to} <- range.segments,
        path <- names(root, from, to),
        not Regex.match?(left_out, path),
        do: path
  end

  defp left_out(root) do
    Gatehouse.Glob.to_regex([
      "**/*.md",
      "openspec/**",
      "**/resource_snapshots/**" | Finish.left_out(root)
    ])
  end

  defp diffs(root, from, to) do
    patches = root |> diff("--patch", from, to) |> String.split(~r/^(?=diff --git )/m, trim: true)
    Enum.zip(names(root, from, to), patches)
  end

  defp names(root, from, to),
    do: root |> diff("--name-only", from, to) |> String.split("\n", trim: true)

  defp diff(root, form, from, to),
    do: Git.run!(root, ["-c", "core.quotepath=off", "diff", "--no-renames", form, from, to])

  defp top(path) do
    case Regex.run(@lib, path) do
      [top] -> top
      nil -> ""
    end
  end

  # One part when the whole diff fits a prompt, else the top directories packed into as few parts
  # as hold them, a directory too large for one part split between its files.
  defp parts(entries) do
    entries
    |> Enum.chunk_by(& &1.top)
    |> Enum.flat_map(&if(bytes(&1) <= @part_bytes, do: [&1], else: Enum.map(&1, fn e -> [e] end)))
    |> Enum.reduce([], fn
      unit, [part | done] ->
        if bytes(part) + bytes(unit) <= @part_bytes,
          do: [part ++ unit | done],
          else: [unit, part | done]

      unit, [] ->
        [unit]
    end)
    |> Enum.reverse()
  end

  defp bytes(entries), do: entries |> Enum.map(&byte_size(&1.diff)) |> Enum.sum()

  defp paths(parts), do: for(part <- parts, e <- part, uniq: true, do: e.path)

  defp cut(parts),
    do: for(part <- parts, bytes(part) > @part_bytes, e <- part, do: e.path <> " (its diff cut)")

  defp prompt(worktree, range, part) do
    subjects =
      worktree
      |> Git.run!(["log", "--first-parent", "--format=%h %s", "#{range.from}..#{range.to}"])
      |> String.split("\n", trim: true)

    {shown, more} = Enum.split(subjects, @subjects)
    more = if more == [], do: "", else: "\n#{length(more)} more landings"

    """
    Review what landed on main, #{span(range)}, in #{worktree}. It has landed: you hold nothing back, and what you find is fixed forward.
    Look for a result a user would see wrong: a wrong amount, quantity or sum, stock or a debt that moves twice or not at all, data of another tenant, an action a role must not reach, lost data, a race, a crash on a real input. Read each changed library file in full and the callers a change touches; judge the landings together, since one may break what another assumes. Skip formatting and taste.
    Report at most 12 findings, the worst first. Each holds `severity` (high, medium or low), `file` and `line`, `message` (what is wrong), `input` (the concrete input or steps that show the wrong result, with the wrong and the right value), `fix`, `area` (money, stock, access, tenant or other) and `blocking`: true only for a high finding you traced in the code.
    List in `unread` each file below you did not read.

    Landings:

    #{Enum.join(shown, "\n")}#{more}

    Files of this review, generated files and prose left out:

    #{Enum.map_join(Enum.uniq_by(part, & &1.path), "\n", & &1.path)}

    The diff:

    #{Prompt.text(Enum.map_join(part, "", & &1.diff), @part_bytes, "the files in #{worktree}")}
    """
  end

  defp in_worktree(root, commit, dir, fun) do
    worktree = Path.join([dir, "worktrees", "train-" <> Repository.name(root)])
    Git.run(root, ["worktree", "remove", "--force", worktree])
    Git.run!(root, ["worktree", "add", "-q", "--detach", worktree, commit])

    try do
      fun.(worktree)
    after
      Git.run(root, ["worktree", "remove", "--force", worktree])
    end
  end

  defp tokens(verdicts) do
    for {_, v} <- verdicts,
        turn <- v.turns,
        key <- ~w(input cache_creation cache_read output),
        reduce: 0,
        do: (sum -> sum + (turn[key] || 0))
  end

  defp attempts(root, kind, from) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == ^kind and data[:from] == ^from)
  end

  # Started reviews of the range count, so one killed with its unit does too; a limit does not.
  defp tries(root, from) do
    limited =
      Ash.Query.filter(attempts(root, "train_review_failed", from), data[:limited] == true)

    Ash.count!(attempts(root, "train_review_started", from)) - Ash.count!(limited)
  end

  defp cooling(root, from, now) do
    since = DateTime.add(now, -@retry_s)
    recent = Ash.Query.filter(attempts(root, "train_review_started", from), inserted_at > ^since)
    if Ash.exists?(recent), do: {:wait, "the last try is under #{@retry_s} s old"}
  end

  # The landings of a day are read together: a review costs the same sessions for one landing as for many.
  defp daily(root, now) do
    since = DateTime.add(now, -@every_s)

    recent =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind == "train_reviewed" and data[:verdict] != "none" and inserted_at > ^since
      )

    if Ash.exists?(recent), do: {:wait, "the last review is under a day old"}
  end

  defp record(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)

  defp last(root) do
    case File.read(path(root)) do
      {:ok, sha} -> String.trim(sha)
      {:error, _} -> nil
    end
  end

  defp mark(root, commit) do
    File.mkdir_p!(Path.dirname(path(root)))
    File.write!(path(root), commit)
  end

  defp path(root) do
    common = Git.run!(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"])
    Path.join([common, "lagrange", "train-reviewed"])
  end

  defp lock(root), do: path(root) <> ".lock"
  defp span(range), do: "#{short(range.from)}..#{short(range.to)}"
  defp short(sha), do: String.slice(sha, 0, 9)
end
