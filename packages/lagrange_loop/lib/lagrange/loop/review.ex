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
  alias Lagrange.Loop.Review.{Figures, Findings, Paths, Weekly}
  alias Lagrange.Loop.Steward.{Drafts, Repository}

  @caps %{daily: 2, weekly: 3}
  @budgets %{daily: 150_000, weekly: 400_000}
  @lines 60
  @report "REVIEW.md"
  @tools "Read,Grep,Glob,Write,Edit"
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
          item: String.t(),
          why: String.t() | nil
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
      ended = session(worktree, prompt(kind, data, report), Keyword.put(opts, :kind, kind))
      settle(kind, root, worktree, base, branch, report, Map.put(ctx, :ended, ended))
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
         Enum.join(Figures.lines(figures, history, date), "\n") <>
         "\n" <> lines_or_none(details),
       "Findings, most lost first:\n" <> lines_or_none(Findings.lines(findings)),
       "Effects of landed changes:\n" <> lines_or_none(effects),
       "Open alerts:\n" <> lines_or_none(alerts)
     ], %{findings: findings, effects: effects}}
  end

  defp inputs(:weekly, root, dir, date, now, _opts), do: Weekly.inputs(root, dir, date, now)

  @doc "The first 40 of `lines` and the count of the others, each line cut at 300 characters; `none` for none."
  @spec lines_or_none([String.t()]) :: String.t()
  def lines_or_none([]), do: "none"

  def lines_or_none(lines) do
    {shown, more} = Enum.split(lines, 40)
    more = if more == [], do: [], else: ["and #{length(more)} more: `mix lagrange.loop inbox`"]
    Enum.join(Enum.map(shown, &String.slice(&1, 0, 300)) ++ more, "\n")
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

    {accepted, extended, drafts, refused} = Paths.sort(@caps[kind], root, worktree, base)

    report =
      if text do
        block =
          if kind == :weekly,
            do: ctx.debt,
            else: Findings.top(ctx.findings, worktree, drafts ++ extended) ++ effects(ctx.effects)

        File.write!(report, cap(kind, text, block))
        report
      end

    commit(
      worktree,
      accepted,
      branch,
      "Review #{kind} #{Path.basename(branch)}: #{length(drafts)} drafts"
    )

    result = %{
      report: report,
      branch: branch,
      drafts: drafts,
      extended: extended,
      refused: refused,
      item: "review:#{kind}:#{String.replace_prefix(Path.basename(branch), "#{kind}-", "")}",
      why: if(is_nil(report), do: why(ctx.ended))
    }

    open_item(root, kind, result)
    ready(root, worktree, drafts)
    result
  end

  defp why({:error, reason}), do: Lagrange.Loop.Turn.Review.error_text(reason)
  defp why(_turn), do: "the session ended and wrote no #{@report}"

  defp commit(_worktree, [], _branch, _message), do: :ok

  defp commit(worktree, accepted, branch, message) do
    Git.run!(worktree, ["add", "--" | accepted])
    Git.run!(worktree, ["commit", "-q", "-m", message], env: Git.runner_env())
    Git.run(worktree, ["push", "-q", "origin", branch])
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

  defp open_item(root, kind, r) do
    refused = Enum.map_join(r.refused, "; ", fn {path, why} -> "#{path} (#{why})" end)

    reason =
      "#{kind} review: report #{r.report || "not written: #{r.why}"}, branch #{r.branch}, " <>
        "drafts #{Enum.join(r.drafts, ", ") |> none()}, extended #{Enum.join(r.extended, ", ") |> none()}" <>
        if(refused == "", do: "", else: ", refused #{refused}")

    name = Repository.name(root)
    prefix = "review:#{kind}:"
    reported = for i <- Inbox.rows(name), i.kind == "review", i.data["report"], do: i.key
    Inbox.close(name, prefix, [r.item | reported])

    Inbox.open(name, %{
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
