defmodule Lagrange.Loop.Review do
  @moduledoc """
  The scheduled platform review (`coding-loop/FR-1906`, `coding-loop/FR-1907`):
  one reviewer session per run in a worktree of the loop repository on the
  branch `review/KIND-DATE`, fed a fixed list of inputs. Its report goes to
  `KIND/DATE.md` under the reviews directory; its new drafts, up to the
  kind's cap, and its extensions of open drafts are committed to the
  branch; every other path it wrote is refused, and one inbox item for the
  orchestrator names the report, the branch and the refusals.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Accounts, Config, Git, Inbox, Prompt}
  alias Lagrange.Loop.Review.{Figures, Findings}
  alias Lagrange.Loop.Steward.{Drafts, Repository}

  @caps %{daily: 2, weekly: 3}
  @budgets %{daily: 150_000, weekly: 400_000}
  @lines 60
  @report "REVIEW.md"
  @tools "Read,Grep,Glob,Write,Edit"
  @status ~r/^status:\s*(\S+)\s*$/m
  @schema %{"type" => "object", "properties" => %{"summary" => %{"type" => "string"}}}

  @prompts %{
    daily: """
    You are the loop's daily platform reviewer. Read the figures and alerts below together, ask what keeps going wrong, and write the change that removes the cause.
    Write the report to REVIEW.md at the worktree's root, at most 60 lines: each figure with its value, the day before and the 7-day median, then your findings.
    """,
    weekly: """
    You are the loop's weekly architecture and test-quality reviewer. Read the week's daily reports, the recurring findings, the most changed library files with the census rows of their packages, and the census of the week before.
    Write the report to REVIEW.md at the worktree's root with the sections `## Architecture`, `## Tests` and `## Process`.
    """
  }

  @rules """
  Write at most CAP new changes under openspec/changes/, each with `.openspec.yaml` holding `status: draft` and a `proposal.md` citing the report REPORT and holding a `## Metric` that names the finding key it measures.
  A finding that names an open draft extends that draft's `## Evidence`; write no parallel draft.
  Edit no approved change, no spec and no file outside openspec/changes/: such an edit is refused and not committed. Approve nothing. Run nothing.
  Budget: session_tokens BUDGET.
  """

  @type result :: %{
          report: Path.t() | nil,
          branch: String.t(),
          drafts: [String.t()],
          extended: [String.t()],
          refused: [{String.t(), String.t()}],
          item: String.t()
        }

  @doc """
  One review of `kind` (`:daily` or `:weekly`). Options: `:root` (the loop
  repository's checkout), `:dir` (the reviews directory), `:base` (default
  `main`), `:now`, `:config`, `:agent` (default the agent CLI),
  `:agent_opts`, `:pool`, `:stream` (the verdict stream) and `:figures`
  (the daily figures, default read by `Lagrange.Loop.Review.Figures`).
  """
  @spec run(:daily | :weekly, keyword()) :: result()
  def run(kind, opts) when kind in [:daily, :weekly] do
    root = Path.expand(Keyword.fetch!(opts, :root))
    reviews = Path.expand(Keyword.fetch!(opts, :dir))
    now = opts[:now] || DateTime.utc_now()
    date = Date.to_iso8601(DateTime.to_date(now))
    dir = Path.join(reviews, to_string(kind))
    File.mkdir_p!(dir)
    base = opts[:base] || "main"
    branch = "review/#{kind}-#{date}"
    worktree = Path.join([reviews, "worktrees", "#{kind}-#{date}"])
    report = Path.join(dir, date <> ".md")
    {data, ctx} = inputs(kind, root, dir, date, now, opts)

    Git.run(root, ["worktree", "remove", "--force", worktree])
    Git.run!(root, ["worktree", "add", "-q", "-B", branch, worktree, base])

    try do
      session(worktree, prompt(kind, data, report), Keyword.put(opts, :kind, kind))
      settle(kind, root, worktree, base, branch, report, ctx)
    after
      Git.run(root, ["worktree", "remove", "--force", worktree])
    end
  end

  defp inputs(:daily, root, dir, date, now, opts) do
    {figures, details} =
      case opts[:figures] do
        nil ->
          {lost, details} = Figures.lost(root, now, opts)
          {Map.merge(Figures.daily(root, now, opts), lost), details}

        given ->
          {given, []}
      end

    Figures.write!(dir, date, figures)
    history = Figures.history(dir, date)
    findings = Findings.rank(figures, root)
    effects = Findings.effects(dir, date, root, findings)

    alerts =
      for i <- Inbox.rows(Repository.name(root)), i.kind == "alert", do: "- #{i.key}: #{i.reason}"

    {[
       "Figures of #{date} (24 hours):\n" <>
         Enum.join(Figures.lines(figures, history, date) ++ details, "\n"),
       "Findings, most lost first:\n" <> lines_or_none(Findings.lines(findings)),
       "Effects of landed changes:\n" <> lines_or_none(effects),
       "Open alerts:\n" <> lines_or_none(alerts)
     ], %{findings: findings, effects: effects}}
  end

  defp inputs(:weekly, root, dir, date, now, _opts) do
    daily = Path.join(Path.dirname(dir), "daily")

    reports =
      for path <- Path.wildcard(Path.join(daily, "*.md")) |> Enum.sort() |> Enum.take(-7),
          do: "### #{Path.basename(path)}\n" <> File.read!(path)

    census = Gatehouse.Tests.Census.rows(root)
    File.write!(Path.join(dir, date <> ".census.tsv"), Gatehouse.Tests.Census.render(census))

    before =
      case Path.wildcard(Path.join(dir, "*.census.tsv"))
           |> Enum.sort()
           |> Enum.filter(&(Path.basename(&1) < date)) do
        [] -> "none"
        older -> File.read!(List.last(older))
      end

    debt = debt(root, now)
    changed = changed(root)
    packages = MapSet.new(changed, &package/1)
    rows = for r <- census, r.package in packages, do: r

    recur =
      for i <- Inbox.rows(Repository.name(root)),
          String.starts_with?(i.key || "", "alert:recur:"),
          do: "- #{i.key}: #{i.reason}"

    {[
       "Daily reports of the week:\n" <> lines_or_none(reports),
       "Recurring findings:\n" <> lines_or_none(recur),
       "The 10 library files with the most commits in 7 days:\n" <>
         lines_or_none(Enum.map(changed, &"- #{&1}")),
       "Census rows of their packages:\n" <> Gatehouse.Tests.Census.render(rows),
       "Census of the week before:\n" <> before,
       "The five nearest debt rows:\n" <> lines_or_none(debt)
     ], %{findings: [], effects: [], debt: debt}}
  end

  defp endings(root, now) do
    Gatehouse.Endings.near(root, DateTime.to_date(now), days: 36_500)
  rescue
    error ->
      [
        %{
          key: "unread",
          item: "the debt rows do not read: #{Exception.message(error)}",
          file: nil,
          until: DateTime.to_date(now),
          owner: "none",
          days: 0
        }
      ]
  end

  # Design D10: the five nearest debt rows of `root`, each with the open draft naming its
  # file or the open item the health pass opened for it.
  defp debt(root, now) do
    drafts = Findings.open_drafts(root)
    items = Inbox.rows(Repository.name(root))

    for e <- Enum.take(endings(root, now), 5) do
      pays =
        Enum.find_value(drafts, fn {id, text} ->
          if e.file && text =~ e.file, do: "draft #{id}"
        end) ||
          Enum.find_value(items, fn i ->
            if String.ends_with?(i.key || "", e.key), do: "item #{i.key}"
          end) ||
          "none"

      "- #{e.until} (#{e.days} days): #{e.item}, owner #{e.owner}; paid by #{pays}"
    end
  end

  defp lines_or_none([]), do: "none"
  defp lines_or_none(lines), do: Enum.join(lines, "\n")

  defp changed(root) do
    case Git.run(root, ["log", "--since=7.days", "--name-only", "--format=", "refs/heads/main"]) do
      {:ok, out} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.filter(&(String.contains?(&1, "lib/") and String.ends_with?(&1, ".ex")))
        |> Enum.frequencies()
        |> Enum.sort_by(fn {path, n} -> {-n, path} end)
        |> Enum.take(10)
        |> Enum.map(&elem(&1, 0))

      {:error, _} ->
        []
    end
  end

  defp package(path) do
    case Path.split(path) do
      [top, name | _] when top in ["packages", "apps"] -> name
      _ -> nil
    end
  end

  defp prompt(kind, data, report) do
    rules =
      @rules
      |> String.replace("CAP", to_string(@caps[kind]))
      |> String.replace("REPORT", report)
      |> String.replace("BUDGET", to_string(@budgets[kind]))

    Enum.join([@prompts[kind], rules | data], "\n")
  end

  defp session(worktree, prompt, opts) do
    config = opts[:config] || Config.load(worktree)
    agent = Keyword.get(opts, :agent, Lagrange.Loop.Agent.Cli)
    entry = get_in(config, [:models, :reviewer, :contained]) || [model: "opus"]
    budget = @budgets[opts[:kind]]

    request = %{
      prompt: prompt,
      system: "",
      settings: Prompt.settings(),
      cwd: worktree,
      model: entry,
      resume: nil,
      schema: @schema,
      tools: @tools,
      env: [],
      on_call: fn context, _call -> if context > budget, do: :halt, else: :cont end
    }

    Accounts.turn(request, &agent.turn(&1, Keyword.get(opts, :agent_opts, [])),
      pool: Keyword.get_lazy(opts, :pool, fn -> Accounts.pool(nil, config) end),
      machine: nil,
      waiting: fn -> :ok end,
      limit_wait: config[:limit_wait],
      session_resumes: 0,
      kind: "review",
      notify: fn _ -> :ok end
    )
  end

  defp settle(kind, root, worktree, base, branch, report, ctx) do
    written = Path.join(worktree, @report)
    text = if File.regular?(written), do: File.read!(written)
    if text, do: File.rm!(written)

    {accepted, extended, drafts, refused} = sort(kind, root, worktree, base)

    report =
      if text do
        block =
          if kind == :weekly,
            do: ctx.debt,
            else: Findings.top(ctx.findings, worktree, drafts ++ extended) ++ effects(ctx.effects)

        File.write!(report, cap(kind, text, block))
        report
      end

    if accepted != [] do
      Git.run!(worktree, ["add", "--" | accepted])

      Git.run!(
        worktree,
        [
          "commit",
          "-q",
          "-m",
          "Review #{kind} #{Path.basename(branch)}: #{length(drafts)} drafts"
        ],
        env: Git.runner_env()
      )

      Git.run(worktree, ["push", "-q", "origin", branch])
    end

    result = %{
      report: report,
      branch: branch,
      drafts: drafts,
      extended: extended,
      refused: refused,
      item: "review:#{kind}:#{String.replace_prefix(Path.basename(branch), "#{kind}-", "")}"
    }

    open_item(root, kind, result)
    ready(root, worktree, drafts)
    result
  end

  defp effects([]), do: []
  defp effects(lines), do: ["", "## Effects", "" | lines]

  # The daily report keeps the runner's block whole and cuts the session's text to fit 60 lines.
  defp cap(:daily, text, block) do
    lines = String.split(String.trim_trailing(text), "\n")
    room = @lines - length(block)

    lines =
      if length(lines) > room,
        do: Enum.take(lines, room - 1) ++ ["(cut #{length(lines) - room + 1} lines)"],
        else: lines

    Enum.join(lines ++ block, "\n") <> "\n"
  end

  defp cap(:weekly, text, block) do
    missing =
      for section <- ["Architecture", "Tests", "Process"],
          not Regex.match?(~r/^## #{section}\s*$/m, text),
          do: "\n## #{section}\n\nThe session wrote no #{section} section.\n"

    text = text <> Enum.join(missing)

    case block do
      [] ->
        text

      lines ->
        debt = "## Process\n\n### Nearest debt\n\n" <> Enum.join(lines, "\n") <> "\n"
        Regex.replace(~r/^## Process[ \t]*$\n?/m, text, debt, global: false)
    end
  end

  # Design D8: a committed new draft that the steward's approve rule passes needs no person.
  defp ready(root, worktree, drafts) do
    for id <- drafts, Drafts.rule(worktree, id, 0.6) == :ok do
      Inbox.open(Repository.name(root), %{
        kind: "process",
        addressee: "orchestrator",
        change: id,
        key: "review-ready:#{id}",
        reason:
          "draft #{id} of the review is ready to approve: the steward's approve rule " <>
            "(coding-loop/FR-594) passes it, so it needs no person",
        evidence: "mix gatehouse.openspec.approve #{id} --check"
      })
    end
  end

  # The paths the session wrote: `{accepted paths, extended drafts, new drafts, refused}`.
  defp sort(kind, root, worktree, base) do
    paths = written(worktree)

    {changes, outside} =
      Enum.split_with(
        paths,
        &match?(["openspec", "changes", id | _] when id != "archive", Path.split(&1))
      )

    by_id = Enum.group_by(changes, &Enum.at(Path.split(&1), 2))

    {extended, new, refused} =
      Enum.reduce(
        Enum.sort(by_id),
        {[], [], Enum.map(outside, &{&1, "outside openspec/changes"})},
        fn
          {id, files}, {ext, new, ref} ->
            case status(Git.run(root, ["show", "#{base}:openspec/changes/#{id}/.openspec.yaml"])) do
              :none ->
                {ext, [{id, files} | new], ref}

              "draft" ->
                {[{id, files} | ext], new, ref}

              other ->
                {ext, new, ref ++ Enum.map(files, &{&1, "edits the #{other} change #{id}"})}
            end
        end
      )

    {fit, unfit} =
      new
      |> Enum.reverse()
      |> Enum.map(fn {id, files} -> {id, files, unfit(worktree, id)} end)
      |> Enum.split_with(&is_nil(elem(&1, 2)))

    {kept, over} = Enum.split(Enum.map(fit, fn {id, files, _} -> {id, files} end), @caps[kind])

    refused =
      refused ++
        for({id, files, why} <- unfit, f <- files, do: {f, "the new change #{id} #{why}"}) ++
        for {_id, files} <- over, f <- files, do: {f, "over the cap of #{@caps[kind]} drafts"}

    extended = Enum.reverse(extended)
    accepted = Enum.flat_map(kept ++ extended, &elem(&1, 1))
    {accepted, Enum.map(extended, &elem(&1, 0)), Enum.map(kept, &elem(&1, 0)), refused}
  end

  defp written(worktree) do
    [["diff", "--name-only", "-z", "HEAD"], ["ls-files", "--others", "--exclude-standard", "-z"]]
    |> Enum.flat_map(fn args ->
      {:ok, out} = Git.run(worktree, args)
      String.split(out, <<0>>, trim: true)
    end)
    |> Enum.uniq()
  end

  defp status({:ok, meta}) do
    case Regex.run(@status, meta) do
      [_, status] -> status
      nil -> "draft"
    end
  end

  defp status({:error, _}), do: :none

  # Why the new change `id` may not be committed, or nil.
  defp unfit(worktree, id) do
    dir = Path.join([worktree, "openspec/changes", id])

    cond do
      status(File.read(Path.join(dir, ".openspec.yaml"))) != "draft" ->
        "is not status draft"

      Findings.section(read(Path.join(dir, "proposal.md"))) == "" ->
        "has no ## Metric"

      true ->
        nil
    end
  end

  defp read(path) do
    case File.read(path) do
      {:ok, text} -> text
      {:error, _} -> ""
    end
  end

  defp open_item(root, kind, r) do
    refused = Enum.map_join(r.refused, "; ", fn {path, why} -> "#{path} (#{why})" end)

    reason =
      "#{kind} review: report #{r.report || "not written"}, branch #{r.branch}, " <>
        "drafts #{Enum.join(r.drafts, ", ") |> none()}, extended #{Enum.join(r.extended, ", ") |> none()}" <>
        if(refused == "", do: "", else: ", refused #{refused}")

    Inbox.open(Repository.name(root), %{
      kind: "review",
      addressee: "orchestrator",
      key: r.item,
      reason: reason,
      evidence: r.report || r.branch,
      data: %{
        "report" => r.report,
        "branch" => r.branch,
        "drafts" => r.drafts,
        "extended" => r.extended,
        "refused" => Enum.map(r.refused, &elem(&1, 0))
      }
    })
  end

  defp none(""), do: "none"
  defp none(text), do: text
end
