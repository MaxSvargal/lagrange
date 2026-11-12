defmodule Lagrange.Loop.PlanRun do
  @moduledoc """
  The plan run (`coding-loop/FR-017`): the planner on the coder's
  machinery on `plan/<change>/<run>`, whose one task is the plan, checked
  by `Lagrange.Loop.PlanCheck` beside the product's gate, with one
  planner session per change. A passed plan lands on the base without an
  archive (`coding-loop/FR-032`) in one runner commit, `plan: ready`
  removed. Under `plan_approval: :auto` a reviewer judges the change and
  its plan, and the change stays approved through
  `Gatehouse.OpenSpec.Approve.approve/3` by the person's rule only when
  nothing says more than the person approved (`coding-loop/FR-027`);
  otherwise, and under `:human`, it lands as a draft.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.{Approve, Contract, Metadata}

  alias Lagrange.Loop.{
    Accounts,
    Config,
    Git,
    HostProfile,
    Inbox,
    Land,
    Locks,
    PlanCheck,
    Reviewer,
    Runner,
    Tasks
  }

  alias Lagrange.Loop.Store.Event

  @rule "loop.plan_approval=auto"

  @doc "The plan run's one task."
  @spec task(Path.t(), String.t()) :: map()
  def task(_worktree, change) do
    %{
      id: "plan",
      change: change,
      text:
        "Plan change #{change}: write its design.md, tasks.md and contract from its proposal and specs. Change no other file. Give each open task a {tokens: N} estimate of the context its coder adds to a session. Mark a task that needs an earlier task's work but shares no path with it {after: N.M}, naming that task, so the runner never takes it first.",
      estimate: nil,
      line: nil,
      paths: ["openspec/changes/#{change}"],
      apps: [],
      plan: true
    }
  end

  @doc "The skill key of a plan run: `:replan` when the change holds `design.md` or `tasks.md`."
  @spec skill_key(Path.t(), String.t()) :: :plan | :replan
  def skill_key(worktree, change) do
    dir = Path.join([worktree, "openspec", "changes", change])

    if File.exists?(Path.join(dir, "design.md")) or File.exists?(Path.join(dir, "tasks.md")),
      do: :replan,
      else: :plan
  end

  @doc """
  The plan run's check: the product's `check` with the plan's findings
  (`Lagrange.Loop.PlanCheck`) added. `opts[:plan_validate]` replaces the
  `openspec validate` call.
  """
  @spec check(function(), keyword(), String.t(), keyword()) :: function()
  def check(check, config, change, opts) do
    proposed = Gatehouse.OpenSpec.settings(opts[:root] || File.cwd!())[:proposed_contract]

    fn dir, gate, base, check_opts ->
      product = check.(dir, gate, base, check_opts)

      plan =
        PlanCheck.findings(dir, change, Git.fork_point(dir, Git.start_point(dir, base, [change])),
          proposed_contract: proposed,
          session_tokens: config[:session_tokens],
          task_share: config[:task_share],
          validate: opts[:plan_validate]
        )

      %{
        product
        | passed: product.passed and plan == [],
          findings: product.findings ++ plan,
          failing: Enum.uniq(product.failing ++ if(plan == [], do: [], else: ["plan"]))
      }
    end
  end

  @doc """
  The change's planner session: the latest plan run's session, its peak
  and closing note, or nil.
  """
  @spec prior(Path.t(), String.t()) :: map() | nil
  def prior(root, change) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "plan_closed" and change == ^change)
    |> Ash.read!()
    |> List.last()
    |> case do
      nil -> nil
      e -> %{session: e.data["session"], peak: e.data["peak"] || 0, note: e.data["note"]}
    end
  end

  @doc """
  Runs the plan of `change` and lands it. Takes the runner's options and
  `:review` (the reviewer's context overrides). `{:ok, outcome, loop}`
  as `Lagrange.Loop.Runner.run/3`, the landing recorded as run events.
  """
  @spec run(Path.t(), String.t(), keyword()) :: {:ok, atom(), struct()} | {:refused, [String.t()]}
  def run(root, change, opts) do
    root = Path.expand(root)

    case Runner.run(root, [change], Keyword.merge(opts, mode: :plan, root: root)) do
      {:ok, :converged, loop} -> land(root, change, loop, opts)
      other -> other
    end
  end

  defp land(root, change, loop, opts) do
    config = Config.load(root)
    worktree = loop.worktree
    run = String.slice(loop.id, 0, 8)
    branch = "plan/#{change}/#{run}"
    fork = Git.fork_point(worktree, Git.start_point(root, loop.base, [change]))
    Git.run!(worktree, ["reset", "-q", "--soft", fork])
    dir = "openspec/changes/#{change}"
    yaml = Path.join([worktree, dir, ".openspec.yaml"])
    drop_plan_ready(yaml)
    settings = Gatehouse.OpenSpec.settings(worktree)

    {approved?, reasons, review} =
      case config[:plan_approval] do
        :auto -> judge(root, worktree, change, config, settings, opts)
        :human -> {false, [], nil}
      end

    {commit, approved?, reasons} =
      if approved? do
        approve(worktree, change, review)
      else
        {draft(worktree, change, yaml, reasons), false, reasons}
      end

    st = %{loop: loop, root: root}
    for t <- (review && review[:turns]) || [], do: Runner.record(st, nil, change, "turn", t)

    if reasons != [] do
      Inbox.open(root, %{
        kind: "question",
        addressee: "person",
        change: change,
        reason: "the plan of #{change} landed as a draft: " <> Enum.join(reasons, "; "),
        evidence: "openspec/changes/#{change}/tasks.md",
        key: "plan:#{change}:#{commit}"
      })
    end

    grade = fn wt ->
      check =
        Keyword.get(opts, :check, &Lagrange.Loop.Gate.check/4).(wt, config[:gate], loop.base,
          env: []
        )

      Runner.trace(st, change, nil, config[:gate], check)
      check
    end

    case Land.land(root, worktree, branch, Land.branch_of(root, loop.base),
           subject: "#{change}: plan",
           grade: grade
         ) do
      {:ok, m} ->
        Runner.record(st, nil, change, "plan_landed", %{
          "merge" => m,
          "commit" => commit,
          "approved" => approved?,
          "reasons" => reasons
        })

        _ = Git.run(root, ["worktree", "remove", "--force", worktree])
        _ = Git.run(root, ["branch", "-D", branch])
        {:ok, :converged, loop}

      {:error, kind, detail} ->
        Runner.record(st, nil, change, "plan_not_landed", %{
          "kind" => Atom.to_string(kind),
          "detail" => inspect(detail, limit: 20)
        })

        {:ok, :waiting, loop}
    end
  end

  defp profile(root, opts) do
    case opts[:profile] || HostProfile.load(root) do
      {:ok, profile} -> profile
      {:error, _} -> nil
      profile -> profile
    end
  end

  defp drop_plan_ready(yaml) do
    text = File.read!(yaml)
    kept = text |> String.split("\n") |> Enum.reject(&String.match?(&1, ~r/^plan:\s*ready\s*$/))
    new = Enum.join(kept, "\n")
    if new != text, do: File.write!(yaml, new)
  end

  defp judge(root, worktree, change, config, settings, opts) do
    radius = Tasks.radius(worktree, change)
    profile = profile(root, opts)

    ctx =
      Map.merge(
        %{
          config: config,
          radius: radius,
          agent: Keyword.get(opts, :agent, Lagrange.Loop.Agent.Cli),
          agent_opts: Keyword.get(opts, :agent_opts, []),
          pool: Accounts.pool(profile),
          machine: profile && {HostProfile.turns_dir(profile), config[:lanes]}
        },
        Map.new(Keyword.get(opts, :review, []))
      )

    review = Reviewer.review(worktree, prompt(worktree, change, root), ctx)

    reasons =
      verdict_reasons(review) ++ widening(worktree, change, settings, radius)

    {reasons == [], reasons, review}
  end

  defp verdict_reasons(%{verdict: :pass, findings: []}), do: []

  defp verdict_reasons(%{verdict: :pass, findings: findings}),
    do: Enum.map(findings, &("the reviewer found: " <> place(&1)))

  defp verdict_reasons(%{verdict: :block, findings: findings}),
    do: [
      "the reviewer blocked the plan" | Enum.map(findings, &("the reviewer found: " <> place(&1)))
    ]

  defp verdict_reasons(%{verdict: :unknown}),
    do: ["the reviewer could not judge the plan twice"]

  defp place(f) do
    at = Enum.join(Enum.reject([f.file, f.line], &is_nil/1), ":")
    if at == "", do: f.message, else: "#{at} #{f.message}"
  end

  @doc """
  What the plan's contract names beyond the proposal and specs of
  `change` in `worktree`: a resource or scenario app neither names, and a
  shape lock on a `contained` change.
  """
  @spec widening(Path.t(), String.t(), map(), atom()) :: [String.t()]
  def widening(worktree, change, settings, radius) do
    dir = Path.join(["openspec", "changes", change])
    keys = Locks.contract_keys(worktree, dir, settings) || %{}
    approved = approved_text(Path.join(worktree, dir))

    resources =
      for r <- Locks.resources(keys), not String.contains?(approved, r["module"]) do
        "the contract names the resource #{r["module"]}, which the proposal and specs do not"
      end

    apps =
      for app <- apps(worktree, dir, settings),
          not String.contains?(approved, app) do
        "the contract names the app #{app}, which the proposal and specs do not"
      end

    shape =
      if radius == :contained and Enum.any?(Locks.of(keys), &String.starts_with?(&1, "shape:")),
        do: ["the contract takes a shape lock on a change whose blast_radius is contained"],
        else: []

    resources ++ Enum.uniq(apps) ++ shape
  end

  defp apps(worktree, dir, settings) do
    ["contract.yaml" | List.wrap(settings[:proposed_contract])]
    |> Enum.find_value([], fn name ->
      with {:ok, text} <- File.read(Path.join([worktree, dir, name])),
           {:ok, %{scenarios: scenarios}} <- Contract.parse(text) do
        for %{app: app} <- scenarios, is_binary(app), do: app
      else
        _ -> nil
      end
    end)
  end

  defp approved_text(dir) do
    [Path.join(dir, "proposal.md") | Path.wildcard(Path.join([dir, "specs", "**", "*.md"]))]
    |> Enum.filter(&File.regular?/1)
    |> Enum.map_join("\n", &File.read!/1)
  end

  defp prompt(worktree, change, _root) do
    dir = "openspec/changes/#{change}"

    """
    Review the plan of change #{change} in #{worktree}.
    The person approved #{dir}/proposal.md and #{dir}/specs/. The plan is #{dir}/design.md, #{dir}/tasks.md and the change's contract.
    Pass only when the plan builds what the proposal and specs approve and nothing more: no task, resource, app or behaviour they do not name. Name each finding with its file and line.
    """
  end

  defp approve(worktree, change, review) do
    person = approval(worktree, change)
    rule = last_commit(worktree, ".gatehouse.exs")

    trailers =
      [
        {"Approval-Commit", person.commit},
        {"Rule-Commit", "#{rule.commit} #{rule.author}"},
        {"Reviewer-Session", review.session},
        {"Reviewer-Model", review.model}
      ]
      |> Enum.reject(fn {_k, v} -> is_nil(v) or String.trim(v) == "" end)

    {:ok, result} =
      Approve.approve(worktree, [change],
        by: {:rule, @rule},
        actor: :runner,
        commit: true,
        person: person.author,
        trailers: trailers
      )

    case result do
      %{approved: [^change], commit: sha} when is_binary(sha) ->
        {sha, true, []}

      %{approved: [^change]} ->
        sha =
          commit(worktree, "#{change}: plan", [
            {"Approved-By", "runner"},
            {"Approval-Rule", @rule},
            {"Person", person.author} | trailers
          ])

        {sha, true, []}

      %{refused: refused} ->
        reasons = Enum.map(refused, fn {_id, why} -> "the approve step refused it: " <> why end)
        yaml = Path.join([worktree, "openspec", "changes", change, ".openspec.yaml"])

        {draft(worktree, change, yaml, reasons), false, reasons}
    end
  end

  defp draft(worktree, change, yaml, reasons) do
    {:ok, meta} = Metadata.parse(File.read!(yaml))

    if Metadata.text(meta, "status") != "draft",
      do: Metadata.put!(yaml, "status", "draft")

    body = if reasons == [], do: [], else: [{"Draft-Because", Enum.join(reasons, "; ")}]
    commit(worktree, "#{change}: plan", body)
  end

  defp commit(worktree, subject, trailers) do
    message =
      if trailers == [],
        do: subject,
        else: subject <> "\n\n" <> Enum.map_join(trailers, "\n", fn {k, v} -> "#{k}: #{v}" end)

    Git.run!(worktree, ["add", "-A"])
    Git.run!(worktree, ["commit", "-q", "--allow-empty", "-m", message], env: Git.runner_env())
    Git.run!(worktree, ["rev-parse", "HEAD"])
  end

  defp approval(worktree, change) do
    path = "openspec/changes/#{change}/.openspec.yaml"

    case Git.run(worktree, [
           "log",
           "-1",
           "--format=%H%x09%an <%ae>",
           "-G^status: approved",
           "--",
           path
         ]) do
      {:ok, line} when line != "" ->
        [sha, author] = String.split(line, "\t", parts: 2)
        %{commit: sha, author: author}

      _ ->
        last = last_commit(worktree, path)
        %{commit: last.commit, author: last.author}
    end
  end

  defp last_commit(worktree, path) do
    case Git.run(worktree, ["log", "-1", "--format=%H%x09%an <%ae>", "--", path]) do
      {:ok, line} when line != "" ->
        [sha, author] = String.split(line, "\t", parts: 2)
        %{commit: sha, author: author}

      _ ->
        %{commit: nil, author: nil}
    end
  end
end
