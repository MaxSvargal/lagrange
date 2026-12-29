defmodule Lagrange.Loop.Settle do
  @moduledoc """
  The runner's own answers to the process asks of its parked runs
  (`coding-loop/FR-1927` to `coding-loop/FR-1932`), once per watch tick. Each
  waiting run addressed to the orchestrator with no recorded answer is read
  into a class, and the class's answer is recorded through
  `Lagrange.Loop.Decide` as the runner, so one winner holds and the watch
  delivers it: a stale ask closes, a lock-only base conflict or a harness
  fault is retried once, a refused commit with nothing staged commits the
  kept tree or resumes the coder, a wait on another task or change becomes a
  hold that lifts itself, a block that is none resumes the coder with that
  line, and a spec gap or a person's step is escalated to the person. Each
  decision is a `settled` event and a log line. `close_stale/3` closes the
  items whose change left the base and the ask items whose run ended.
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Loop.{Blocked, Causes, Decide, Git, Inbox, MachineCheck}
  alias Gatehouse.OpenSpec.Tasks, as: TaskLine
  alias Lagrange.Loop.Store.{Event, Item, Loop}

  @by [by: :orchestrator, person: "runner", surface: "runner", session: nil]
  @derived ~r{(^|/)(mix\.lock|package-lock\.json)$|(^|/)priv/gettext/.*\.pot?$}
  @base_ask ~r/^the base (\S+) moved and conflicts with branch (\S+) in: (.*?); merge /s
  @harness [
    "the gate failed and named no step, a harness fault",
    "the machine failed the gate (",
    "harness fault:"
  ]
  @stale_kinds ~w(wait notice in_progress same_ask spend question ask)
  @machine ~w(harness base_moved stale_approval wall_time) ++ MachineCheck.kinds()
  @min_age 15 * 60
  @merge_answers 2
  @limit "limit refused: "

  @not_blocker ~r/let the runner|runner's check (judge|decide)|not started|no diff of mine|have not (started|made)|nothing of mine/i
  @over_budget ~r/tool limits?|time limit|did not end within|too large for|over (the )?budget|out of tokens|session's calls sum|cannot finish inside/i
  @spec_gap ~r/contradicts|ambiguous|the spec (says|does not say)|which of (the|these)|not specified|leaves open/i
  @needs_person ~r/\bperson\b|operator|owner|go-ahead|converge|approve|sign(ed)?[ -]in|\/login|after the deploy|a week|measure|on the loop host|checkout on this machine|only a person can|test_integrity|sudo/i

  @type action ::
          {:close, String.t()}
          | {:retry, String.t()}
          | {:answer, String.t()}
          | {:hold, String.t(), String.t()}
          | {:escalate, String.t()}
          | {:alert, String.t()}

  @type decision :: %{run: String.t(), class: String.t(), action: atom(), reason: String.t()}

  @doc """
  Settles the open process asks of `root` at the base `commit`; `config` is
  the loop's settings (its `standing:` choices). `opts[:probe]`, a function
  of no argument, runs one probe session (`Lagrange.Loop.Probe`) and answers
  whether the agent CLI accepted it; it runs once a tick, and only when a run
  waits on a limit refusal (`coding-loop/FR-013`). Only an ask or item older
  than #{@min_age} seconds at `opts[:now]` (default now) is read. The
  decisions made, oldest run first.
  """
  @spec tick(Path.t(), String.t(), keyword() | nil, keyword()) :: [decision()]
  def tick(root, commit, config, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    names = names(root, commit)
    standing = (config || [])[:standing] || []
    open = Causes.open(root)
    probe = Keyword.get(opts, :probe, fn -> false end)

    accepted =
      Enum.any?(open, &(is_binary(&1.ask) and limited?(&1.ask) and old?(&1, now))) and probe.()

    ctx = %{names: names, standing: standing, accepted: accepted}

    judged = Enum.map(open, &{&1, own_base(root, &1, commit, ctx)})

    decisions =
      for {run, {at, run_ctx}} <- judged,
          is_binary(run.ask),
          old?(run, now),
          not String.starts_with?(run.ask, "withdrawn:"),
          machine_ask?(run.ask) or Decide.addressee(root, run) == "orchestrator",
          {class, action} = classify(root, at, run, run_ctx),
          action != nil,
          decision = act(root, run, class, action),
          do: decision

    close_stale(root, names ++ for({run, {at, _}} <- judged, at != commit, do: run.change), now)
    decisions
  end

  # A run whose change is open only on its loop's own base, such as an
  # intake branch, is judged at that base rather than closed as gone.
  defp own_base(root, run, commit, ctx) do
    with false <- ctx.names == [] or run.change in ctx.names,
         {:ok, %{base: base}} when is_binary(base) <- Ash.get(Loop, run.loop_id),
         {:ok, sha} <- Git.run(root, ["rev-parse", "--verify", "--quiet", base <> "^{commit}"]),
         sha = String.trim(sha),
         names = names(root, sha),
         true <- run.change in names do
      {sha, %{ctx | names: names}}
    else
      _ -> {commit, ctx}
    end
  end

  @doc """
  The class of `run`'s ask and the runner's action for it, or `{class, nil}`
  where the ask stays for its addressee. `ctx` holds `:names`, the change
  names open at `commit`, and `:standing`.
  """
  @spec classify(Path.t(), String.t(), struct(), map()) :: {String.t(), action() | nil}
  def classify(root, commit, run, ctx) do
    tasks = tasks(root, commit, run.change)
    sha = String.slice(commit, 0, 12)

    cond do
      ctx.names != [] and run.change not in ctx.names ->
        {"stale", {:close, "#{run.change} is no longer an open change on the base #{sha}"}}

      tasks == :gone ->
        {"other", nil}

      tasks[run.task] == nil ->
        {"stale",
         {:close, "task #{run.task} is no longer a task of #{run.change} on the base #{sha}"}}

      tasks[run.task].done ->
        {"stale", {:close, "task #{run.task} of #{run.change} is ticked on the base #{sha}"}}

      run.kind in @machine ->
        {"machine", nil}

      true ->
        ask(root, run, Map.merge(ctx, %{tasks: tasks, sha: sha}))
    end
  end

  @doc """
  The class and the line this pass would answer the ask `text` of `run`
  with, at the base `commit`, for the runner to give in the run's session before any item
  opens (`coding-loop/FR-10402`); nil when the pass would hold, escalate or
  leave it.
  """
  @spec in_session(Path.t(), String.t(), struct(), String.t()) :: {String.t(), String.t()} | nil
  def in_session(root, commit, run, text) do
    case classify(root, commit, %{run | ask: text}, %{names: names(root, commit), standing: []}) do
      {class, {:answer, line}} -> {class, line}
      _ -> nil
    end
  end

  defp ask(root, run, ctx) do
    text = run.ask

    cond do
      match = Regex.run(@base_ask, text) ->
        base_moved(root, run, match, ctx)

      cause = Blocked.env_fault(text) ->
        environment(root, run, cause, text)

      String.starts_with?(text, "the repository's hook refused") ->
        refused(root, run, text, ctx)

      Enum.any?(@harness, &String.starts_with?(text, &1)) ->
        harness(root, run, text)

      String.starts_with?(text, "overflow: ") ->
        overflow(run, ctx)

      limited?(text) ->
        limit(ctx)

      String.starts_with?(text, "blocked: task ") ->
        blocked(root, run, text, ctx)

      true ->
        {"other", nil}
    end
  end

  # `coding-loop/FR-1929`: derived files only are the runner's to regenerate on
  # a fresh start; a real conflict goes to the coder under `base_moved: :merge`.
  defp base_moved(root, run, [_, base, branch, rest], ctx) do
    paths = String.split(rest, ", ", trim: true)

    cond do
      Enum.all?(paths, &(&1 =~ @derived)) and tries(root, run, "base_derived") == 0 ->
        {"base_derived",
         {:retry,
          "the base moved under derived files only (#{rest}); the runner starts the task again " <>
            "on the base and regenerates them"}}

      ctx.standing[:base_moved] == :merge and
          run_tries(run, "base_conflict") < @merge_answers ->
        {"base_conflict",
         {:answer,
          "merge #{base} (the ref, not a sha) into #{branch} and resolve #{rest}: keep the base's " <>
            "lines for code other changes own, re-apply this task's edits on top and regenerate " <>
            "derived files, then end the turn (runner settle base_conflict)"}}

      true ->
        {"base_conflict", nil}
    end
  end

  # `coding-loop/FR-1930`
  defp refused(root, run, text, ctx) do
    if String.contains?(text, "nothing is staged") do
      ref = with [_, ref] <- Regex.run(~r/kept at (\S+?)\.?\s/, text <> " "), do: ref

      cond do
        sha = Blocked.task_commit(root, run.branch, run.change, run.task) ->
          {"hook_nothing_staged",
           {:close,
            "task #{run.task} is already committed at #{String.slice(sha, 0, 12)} on #{run.branch}"}}

        is_binary(ref) and changed?(root, ref) ->
          {"hook_nothing_staged", {:answer, "subject: " <> subject(ctx.tasks[run.task], run)}}

        true ->
          {"hook_nothing_staged",
           {:answer,
            "nothing was staged because the turn left no change: make task #{run.task}'s edits, " <>
              "tick it in tasks.md and end the turn, or end with a blocked note that names its " <>
              "evidence (runner settle hook_nothing_staged)"}}
      end
    else
      once(root, run, "hook_findings", fn ->
        {:answer,
         "the hook's findings above are this task's to fix: fix them in the kept tree, run the " <>
           "step they name with mix gatehouse.step NAME until it passes, and end the turn " <>
           "(runner settle hook_findings)"}
      end)
    end
  end

  # `coding-loop/FR-1930`: once on a fresh seat, then an alert naming the harness.
  defp harness(root, run, text) do
    if tries(root, run, "harness") == 0 do
      {"harness",
       {:retry, "the gate's harness failed; the runner starts the task again on a fresh seat"}}
    else
      line = text |> String.split("\n") |> hd() |> String.slice(0, 240)

      {"harness",
       {:alert,
        "run #{short(run)} of #{run.change} #{run.task} failed on the harness again after one " <>
          "retry: #{line}"}}
    end
  end

  # `coding-loop/FR-10195`: a machine fault is run again on a fresh slot up to
  # `Blocked.env_limit/0` times, then alerted to the orchestrator; never the person's.
  defp environment(root, run, cause, text) do
    if tries(root, run, "environment") < Blocked.env_limit() do
      {"environment",
       {:retry, "a machine fault (#{cause}); the runner starts the task again on a fresh slot"}}
    else
      {"environment",
       {:alert,
        "run #{short(run)} of #{run.change} #{run.task} met the machine fault #{cause} " <>
          "#{Blocked.env_limit()} times; heal it on the host: " <>
          (text |> String.split("\n") |> hd() |> String.slice(0, 240))}}
    end
  end

  @doc """
  Whether `ask` waits on the machine, not on a decision: a usage limit
  refusal or a machine fault (`Blocked.env_fault/1`). The runner settles it,
  and the orchestrator may answer it, whoever it was escalated to
  (`coding-loop/FR-10195`, `coding-loop/FR-10197`).
  """
  @spec machine_ask?(String.t() | nil) :: boolean()
  def machine_ask?(ask), do: is_binary(ask) and (limited?(ask) or Blocked.env_fault(ask) != nil)

  @doc "The ask of a run a usage limit refusal parked (`coding-loop/FR-013`)."
  @spec limit_ask(String.t()) :: String.t()
  def limit_ask(text), do: @limit <> text

  @doc "Whether `ask` is the ask of a run a usage limit refusal parked."
  @spec limited?(String.t()) :: boolean()
  def limited?(ask), do: String.starts_with?(ask, @limit)

  # `coding-loop/FR-013`: a run a refusal parked starts again once a probe
  # session is accepted; until then it waits, named to no one.
  defp limit(ctx) do
    if Map.get(ctx, :accepted, false),
      do:
        {"limit",
         {:retry, "a probe session was accepted; the runner starts the refused turn again"}},
      else: {"limit", nil}
  end

  defp overflow(run, ctx) do
    if ctx.standing[:overflow] == :split,
      do:
        {"overflow",
         {:answer,
          "split: split the rest of task #{run.task} in tasks.md into subtasks around what is " <>
            "done, each within one session's soft share, and end the turn (runner settle overflow)"}},
      else: {"overflow", nil}
  end

  # `coding-loop/FR-1931`
  defp blocked(root, run, text, ctx) do
    why = text |> String.replace(~r/^blocked: task \S+: /, "")
    waits = waits(why, run, ctx)

    cond do
      waits != nil ->
        waits

      why =~ @not_blocker ->
        {"not_a_blocker",
         {:answer,
          "this is not a blocker: the runner's check judges the tree after your turn. Make task " <>
            "#{run.task}'s edits, run its focused tests and end the turn " <>
            "(runner settle not_a_blocker)"}}

      why =~ @over_budget ->
        {"over_budget",
         {:answer,
          "split: split the rest of task #{run.task} in tasks.md into subtasks that each fit one " <>
            "session and one tool call's time, and end the turn (runner settle over_budget)"}}

      why =~ @spec_gap ->
        {"spec_gap", {:escalate, "a spec question the change's text does not answer"}}

      why =~ @needs_person ->
        {"needs_person", {:escalate, "a step only a person or the host's operator takes"}}

      true ->
        once(root, run, "unclassified", fn ->
          {:answer,
           "name the block in your closing note as `blocked` with kind " <>
             Enum.join(Lagrange.Loop.Blocked.kinds(), ", ") <>
             ", `on` and its evidence; if it is none of these, decide with the best practice, " <>
             "record it and go on with task #{run.task} (runner settle unclassified)"}
        end)
    end
  end

  # The earlier tasks of the run's change, or another open change, the text names.
  defp waits(why, run, ctx) do
    ids = Regex.scan(~r/\b(\d+(?:\.\d+)+)\b/, why, capture: :all_but_first) |> List.flatten()
    order = ctx.tasks |> Enum.sort_by(fn {_id, t} -> t.at end) |> Enum.map(&elem(&1, 0))
    earlier = Enum.take_while(order, &(&1 != run.task))
    named = ids |> Enum.uniq() |> Enum.filter(&(&1 in earlier))
    {open, done} = Enum.split_with(named, &(not ctx.tasks[&1].done))

    change =
      Enum.find(
        ctx.names,
        &(&1 != run.change and String.contains?(why, &1) and
            why =~ ~r/(?<![\w-])#{Regex.escape(&1)}(?![\w-])/)
      )

    cond do
      open != [] ->
        {"waits_on_task",
         {:hold, "after:" <> hd(open), "names open task #{Enum.join(open, ", ")}"}}

      is_binary(change) ->
        {"waits_on_change", {:hold, "change:" <> change, "names the open change #{change}"}}

      done != [] ->
        {"waits_on_task",
         {:answer,
          "task #{Enum.join(done, ", ")} of #{run.change} is ticked on the base #{ctx.sha}: merge " <>
            "the base into the branch and go on with task #{run.task} (runner settle waits_on_task)"}}

      true ->
        nil
    end
  end

  # A class the runner answers once per task; the second time it escalates.
  defp once(root, run, class, answer) do
    if tries(root, run, class) == 0,
      do: {class, answer.()},
      else: {class, {:escalate, "the runner's #{class} answer did not settle it"}}
  end

  @doc "Records `action` for `run` of `root` and its `settled` event and log line; the decision, or nil."
  @spec act(Path.t(), struct(), String.t(), action()) :: decision() | nil
  def act(root, run, class, action) do
    result =
      try do
        apply_action(root, run, action)
      rescue
        e -> {:error, Exception.message(e)}
      end

    case result do
      :ok ->
        {verb, reason} = said(action)
        decision = %{run: run.id, class: class, action: verb, reason: reason}
        event(root, run, decision)

        Logger.info(
          "settle: #{Path.basename(root)} #{run.change} #{run.task} run #{short(run)}: " <>
            "#{class} -> #{verb} (#{reason})"
        )

        decision

      {:error, reason} ->
        Logger.info("settle: #{Path.basename(root)} run #{short(run)}: #{class} left: #{reason}")
        nil
    end
  end

  @retried "retried: "

  @doc "Whether `reason` is that of a run withdrawn to be started again."
  @spec retried?(String.t()) :: boolean()
  def retried?(reason), do: String.starts_with?(reason, @retried)

  @doc "Closes the running `run` as stale for `reason` (`coding-loop/FR-12305`); its loop is the caller's to end."
  @spec close_live(Path.t(), struct(), String.t()) :: struct()
  def close_live(root, run, reason) do
    run = Inbox.withdraw_run(root, run, "settled: " <> reason)
    event(root, run, %{class: "stale", action: :close, reason: reason})
    run
  end

  defp apply_action(root, run, {:answer, text}),
    do: decided(Decide.decide(root, {:run, run.id}, text, @by))

  defp apply_action(root, run, {verb, reason}) when verb in [:close, :retry] do
    prefix = if verb == :retry, do: @retried, else: "settled: "

    effect = fn {:run, run, _item}, _answer ->
      Inbox.withdraw_run(root, run, prefix <> reason)
      :ok
    end

    decided(Decide.decide(root, {:run, run.id}, "close: " <> reason, @by ++ [effect: effect]))
  end

  defp apply_action(root, run, {:hold, hold, evidence}) do
    effect = fn {:run, run, _item}, _answer ->
      held(root, run, hold, evidence)
      :ok
    end

    decided(Decide.decide(root, {:run, run.id}, "hold: " <> hold, @by ++ [effect: effect]))
  end

  defp apply_action(root, run, {:escalate, _why}) do
    case Decide.escalate(root, {:run, run.id}, @by) do
      {:ok, _item} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp apply_action(root, run, {:alert, text}) do
    root
    |> Inbox.alert(nil, %{
      kind: "alert",
      addressee: "orchestrator",
      change: run.change,
      task: run.task,
      reason: text,
      key: "settle:harness:#{run.change}:#{run.task}"
    })
    |> case do
      :new -> :ok
      :open -> {:error, "its alert is open"}
    end
  end

  defp decided({:ok, :decided, _}), do: :ok
  defp decided({:ok, :already_applied}), do: {:error, "already applied"}
  defp decided({:error, reason}), do: {:error, reason}

  # `coding-loop/FR-779`'s hold, placed on a run that parked with an ask.
  defp held(root, run, hold, evidence) do
    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: root,
        change: run.change,
        task: run.task,
        kind: "verdict",
        data: %{
          "task" => run.task,
          "verdict" => "held",
          "hold" => hold,
          "blocked_kind" =>
            if(String.starts_with?(hold, "after:"), do: "waits_on_task", else: "waits_on_change"),
          "evidence" => "runner settle: the ask " <> evidence,
          "ref" => run.ref
        }
      },
      action: :record
    )

    Ash.update!(run, %{}, action: :settle_hold)
    Inbox.settled(run)
  end

  defp said({:hold, hold, evidence}), do: {:hold, "#{hold}: the ask #{evidence}"}
  defp said({verb, text}), do: {verb, text}

  defp event(root, run, decision) do
    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: root,
        change: run.change,
        task: run.task,
        kind: "settled",
        data: %{
          "run" => run.id,
          "class" => decision.class,
          "action" => to_string(decision.action),
          "reason" => decision.reason
        }
      },
      action: :record
    )
  end

  defp run_tries(run, class) do
    Event
    |> Ash.Query.filter(
      task_run_id == ^run.id and kind == "settled" and fragment("?->>'class'", data) == ^class
    )
    |> Ash.count!()
  end

  # The runner's earlier decisions of `class` on the task of `run`, over every run of it.
  defp tries(root, run, class) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      change == ^run.change and task == ^run.task and kind == "settled" and
        fragment("?->>'class'", data) == ^class
    )
    |> Ash.count!()
  end

  @doc """
  Closes the open orchestrator items of `root` that no longer wait on
  anything (`coding-loop/FR-1932`): an item of a change not in `names`, the
  base's open changes, an undecided ask item whose run no longer waits,
  and a notice whose `until` or `resume at` time is past.
  The closed items.
  """
  @spec close_stale(Path.t(), [String.t()], DateTime.t()) :: [struct()]
  def close_stale(root, names, now \\ DateTime.utc_now()) do
    open = if names == [], do: nil, else: MapSet.new(names)
    waiting = MapSet.new(Inbox.waiting(root), &("ask:" <> &1.id))

    for item <- Inbox.rows(root) ++ ask_items(root),
        item.addressee == "orchestrator",
        item.kind in @stale_kinds,
        is_nil(item.decision),
        old?(item, now),
        gone?(item, open) or ended_ask?(item, waiting) or expired?(item, now) do
      Logger.info(
        "settle: #{Path.basename(root)} closed the stale #{item.kind} item #{String.slice(item.id, 0, 8)}"
      )

      Ash.update!(item, %{}, action: :close)
    end
  end

  # The open items that hold the decision on a run's ask, which `Inbox.rows/1` leaves out.
  defp ask_items(root) do
    Item
    |> Ash.Query.filter(
      repo_root == ^root and is_nil(closed_at) and fragment("? LIKE 'ask:%'", target)
    )
    |> Ash.read!()
  end

  defp gone?(_item, nil), do: false
  defp gone?(%{change: change}, open) when is_binary(change), do: not MapSet.member?(open, change)
  defp gone?(_item, _open), do: false

  defp ended_ask?(%{target: "ask:" <> _ = target}, waiting),
    do: not MapSet.member?(waiting, target)

  defp ended_ask?(_item, _waiting), do: false

  # A notice whose reason names the time it holds until, and that time is past.
  defp expired?(%{kind: "notice", reason: reason}, now) when is_binary(reason) do
    with [_, at] <- Regex.run(~r/(?:until|resume at) (\d{4}-\d\d-\d\dT[\d:.]+Z)/, reason),
         {:ok, at, _} <- DateTime.from_iso8601(at) do
      DateTime.compare(at, now) == :lt
    else
      _ -> false
    end
  end

  defp expired?(_item, _now), do: false

  defp old?(row, now), do: DateTime.diff(now, row.inserted_at, :second) >= @min_age

  # The open change names at `commit`.
  defp names(root, commit) do
    case Git.run(root, ["ls-tree", "-d", "--name-only", commit <> ":openspec/changes"]) do
      {:ok, out} -> out |> String.split("\n", trim: true) |> Enum.reject(&(&1 == "archive"))
      {:error, _} -> []
    end
  end

  # `change`'s tasks at `commit`, by id: `%{done:, at:, text:}`, or `:gone`.
  defp tasks(root, commit, change) do
    case Git.run(root, ["show", "#{commit}:openspec/changes/#{change}/tasks.md"]) do
      {:ok, text} ->
        # `coding-loop/FR-2045`: one reader; a `- [~]` task is open.
        for(
          line <- String.split(text, "\n"),
          task = TaskLine.line(line),
          task && task.id,
          do: task
        )
        |> Enum.with_index()
        |> Enum.reduce(%{}, fn {task, at}, acc ->
          Map.put_new(acc, task.id, %{done: task.box == :ticked, at: at, text: task.text})
        end)

      {:error, _} ->
        :gone
    end
  end

  # Whether the kept commit `ref` changes its parent's tree.
  defp changed?(root, ref) do
    with {:ok, tree} <- Git.run(root, ["rev-parse", ref <> "^{tree}"]),
         {:ok, parent} <- Git.run(root, ["rev-parse", ref <> "^^{tree}"]) do
      tree != parent
    else
      _ -> false
    end
  end

  defp subject(%{text: text}, run) do
    line =
      text
      |> String.replace(~r/\{[^}]*\}/, "")
      |> String.replace("`", "")
      |> String.split(~r/\.(\s|$)/, parts: 2)
      |> hd()
      |> String.trim()

    if line == "", do: "Task #{run.task} of #{run.change}", else: String.slice(line, 0, 64)
  end

  defp short(run), do: String.slice(run.id, 0, 8)
end
