defmodule Lagrange.Loop.Steward do
  @moduledoc """
  The loop host's steward (`coding-loop/FR-365` to `FR-368`): each pass
  reads the policy file (`Lagrange.Loop.Steward.Policy`) and the
  repository's rows of the verdict stream, and for each row an entry's
  trigger matches checks, in the runner and not in a prompt, the kill switch
  (`Lagrange.Loop.Steward.Pause`), the budget
  (`Lagrange.Loop.Steward.Budget`), the author check
  (`Lagrange.Loop.Steward.Authorship`) and the action's own preconditions
  before it calls the verb (`Lagrange.Loop.Steward.Actions`). What fails a
  check is escalated to the digest (`Lagrange.Loop.Steward.Digest`); every
  action gets a start and a result row (`Lagrange.Loop.Steward.Audit`).

  `run/1` runs one pass for each repository the policy names
  (`coding-loop/FR-620`), each in the steward's checkout of it.

  A shadow pass (`coding-loop/FR-497`) decides by the same checks through
  `Lagrange.Loop.Steward.Shadow`, and in place of each action and
  escalation records what it would do; it saves no state and writes no
  stream row or digest entry.

  A rule entry (`coding-loop/FR-1653`, `FR-1654`) answers or closes an open
  ask by a rule of `Lagrange.Loop.Steward.AskRules`, at most `per_run` times
  per run and `answers_per_day` a day; its first act pass decides in shadow,
  and the pass after one that decided an ask with no failure makes it live
  (`coding-loop/FR-1655`). The rule `waits_on_change` holds its run in the
  state's `waits`; each live pass resumes a held run whose change landed,
  drops the hold of a run closed meanwhile and escalates a hold older than
  `hold_days` once, each step a digest row (`coding-loop/FR-1879`,
  `coding-loop/FR-1880`).

  A `seat_below_target` row (`coding-loop/FR-563`) is a trigger like any
  other: the policy's entries on it refill the seat in their order, an
  `answer` taking the ask the row names, and each act's rows name the seat,
  the cause and the slots.

  Every act pass, held or not, keeps the repository's stall item
  (`Lagrange.Loop.Steward.Stall`). An act pass not held starts lost lanes again
  and lands the ones the host's lane reports mark done
  (`Lagrange.Loop.Steward.HandbackLand`), the landing left to `land/2` where the
  host runs it apart (`coding-loop/FR-12474`), and once a UTC day, where the
  policy's `backlog` names the repository and no landing of it runs, archives
  its finished changes (`Lagrange.Loop.Steward.Backlog`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Verdicts, VerdictReact}

  alias Lagrange.Loop.Steward.{
    AskRules,
    Audit,
    Authorship,
    Backlog,
    Budget,
    Deny,
    Digest,
    Drafts,
    HandbackLand,
    HostActions,
    Pause,
    Policy,
    Repository,
    Shadow,
    Stall
  }

  @per_run 2
  @hold_days 7
  # Under the 6 hours the landing's unit has (`lagrange_landing_wall` of the loop_host role).
  @land_deadline 19_800_000
  @duplicate_ratio 0.6

  @type result ::
          {String.t(),
           String.t() | {:error, term()} | {:escalated, String.t()} | {:shadow, Shadow.t()}}

  @doc """
  One run of the steward (`coding-loop/FR-620`): a pass for each repository
  the policy names, in the order it first names them, each in the steward's
  checkout of it; `{repository, its results}` in that order. The home
  repository is the one of `opts[:root]`; another's checkout is the
  directory of its name in `opts[:checkouts]`, else beside the home
  checkout. A missing checkout, or one of another repository, is one
  escalation in that repository's digest and no pass. A policy that does
  not read is one pass of the home repository, which escalates it.

  The hold of the home repository, or of no repository, stops the whole run
  (`coding-loop/FR-621`); another repository's hold stops its own pass.

  Options as `pass/1`, with `:checkouts`, `:units`, the directory of the
  health probe's files, and `:land`, false where `land/2` lands the lanes.
  """
  @spec run(keyword()) :: [{String.t(), [result()]}]
  def run(opts) do
    opts = Keyword.put(opts, :root, Path.expand(Keyword.fetch!(opts, :root)))
    home = opts[:repo] || Repository.name(opts[:root])

    opts = Keyword.put(opts, :home, opts[:root])

    # FR-1615: an account that cannot write the audit decides nothing.
    with nil <- if(opts[:shadow] != true, do: unwritable(opts)) do
      held = Pause.held(opts[:root])

      cond do
        # FR-621, design D4; a shadow names the hold in its passes and goes on.
        held && opts[:shadow] != true ->
          paused = [{"paused", held}]
          passed(opts, DateTime.utc_now(), paused)
          [{home, paused}]

        opts[:shadow] == true ->
          {opts, note} = shadow_log(opts)

          case run_repos(home, opts) do
            [{repo, results} | rest] when note != nil -> [{repo, [note | results]} | rest]
            run -> run
          end

        true ->
          run_repos(home, opts)
      end
    else
      text -> [{home, [{"audit", {:error, text}}]}]
    end
  end

  # FR-1883: a shadow that cannot write the decision log writes no row and says so once.
  defp shadow_log(opts) do
    path = Audit.path(opts)

    case writable(path) do
      :ok ->
        {opts, nil}

      {:error, why} ->
        text =
          "the decision log #{path} is not writable by this account (#{why}); this shadow " <>
            "pass writes no decision row; pass --log PATH to keep them"

        opts = Keyword.put(opts, :no_log, true)

        {opts,
         Shadow.record(context(opts), "log", nil, nil, %{
           kind: :note,
           outcome: "no decision log",
           why: text
         })}
    end
  end

  defp unwritable(opts) do
    stream = opts[:stream] || Verdicts.path()

    Enum.find_value([Audit.path(opts), opts[:state] || stream <> ".steward", stream], fn path ->
      case writable(path) do
        :ok -> nil
        {:error, why} -> "the steward cannot write #{path} (#{why}) and decides nothing"
      end
    end)
  end

  defp writable(path) do
    if File.exists?(path) do
      with {:ok, io} <- File.open(path, [:append]), do: File.close(io)
    else
      dir = existing_dir(Path.dirname(path))
      probe = Path.join(dir, ".steward-write-check-#{Gatehouse.TempPath.unique()}")

      with :ok <- File.write(probe, ""), do: File.rm(probe)
    end
    |> case do
      :ok -> :ok
      {:error, reason} -> {:error, :file.format_error(reason)}
    end
  end

  defp existing_dir(dir) do
    if File.dir?(dir) or Path.dirname(dir) == dir,
      do: dir,
      else: existing_dir(Path.dirname(dir))
  end

  defp run_repos(home, opts) do
    case Policy.read(Policy.path(opts)) do
      {:ok, policy} ->
        {run, _state} =
          policy.entries
          |> Enum.map(& &1.repo)
          |> Enum.uniq()
          |> Enum.map_reduce(nil, fn repo, carry ->
            opts = Keyword.merge(opts, read: policy, carry: carry)
            {state, results} = run_repo(repo, home, opts)
            {{repo, results}, state}
          end)

        if opts[:shadow] != true, do: unnamed(policy, home, opts)
        run

      {:error, _reason} ->
        [{home, pass(opts)}]
    end
  end

  @doc """
  One landing of the finished and offered lanes of `repo`, apart from the
  passes and with hours to end in (`coding-loop/FR-12474`): `{lane, outcome}`
  of each, or why the steward lands nothing there. Options as `run/1`.
  """
  @spec land(String.t(), keyword()) :: {:ok, [{String.t(), String.t()}]} | {:error, String.t()}
  def land(repo, opts) do
    home = Path.expand(Keyword.fetch!(opts, :root))
    path = Path.join(opts[:checkouts] || Path.dirname(home), repo)

    with {:ok, policy} <- Policy.read(Policy.path(opts)),
         {_, true} <- {:named, Enum.any?(policy.entries, &(&1.repo == repo))},
         {:ok, root} <-
           if(repo == Repository.name(home),
             do: {:ok, home},
             else: Repository.checkout(path, repo)
           ),
         ctx = context(Keyword.merge(opts, root: root, repo: repo, home: home)),
         nil <- held(ctx) do
      {:ok, handbacks(ctx, land: true, deadline: @land_deadline)}
    else
      {:named, false} -> {:error, "the policy #{Policy.path(opts)} names no entry of #{repo}"}
      {:error, why} -> {:error, "#{why}"}
      held -> {:error, held}
    end
  end

  defp run_repo(home, home, opts), do: run_pass(Keyword.put(opts, :repo, home))

  defp run_repo(repo, _home, opts) do
    path = Path.join(opts[:checkouts] || Path.dirname(opts[:root]), repo)

    case Repository.checkout(path, repo) do
      {:ok, root} ->
        opts = Keyword.merge(opts, root: root, repo: repo)
        checkout_back(repo, root, opts)
        run_pass(opts)

      {:error, why} ->
        {opts[:carry], [no_checkout(repo, path, why, opts)]}
    end
  end

  # A checkout found after one was missing ends its log streak with an ok row.
  defp checkout_back(repo, root, opts) do
    ctx = context(opts)
    state = state(ctx.state_path)

    if not ctx.shadow and Map.has_key?(state["checkouts"] || %{}, repo) do
      Audit.note(ctx, "result checkout: ok: the checkout of #{repo} at #{root} is back")
      save!(ctx, Map.update!(state, "checkouts", &Map.delete(&1, repo)))
    end
  end

  # FR-1614: a repository of the stream that no entry names is said once a day.
  defp unnamed(policy, home, opts) do
    named = Enum.map(policy.entries, & &1.repo)

    rows = Verdicts.read(opts[:stream] || Verdicts.path())

    repos =
      for %{"repo" => repo} = row when is_binary(repo) <- rows,
          row["row"] != "steward",
          repo not in named,
          uniq: true,
          do: repo

    Enum.each(repos, fn repo ->
      text =
        "the stream holds rows of #{repo}, which no entry of the policy " <>
          "#{Policy.path(opts)} names, so the steward passes none of them"

      entry = %{key: "no entry:#{repo}", kind: "no entry", text: text}
      Digest.add(opts[:root], opts[:now] || DateTime.utc_now(), entry, opts[:notify], home)
    end)
  end

  @doc "The output lines of a run, each naming the repository its pass was for."
  @spec lines([{String.t(), [result()]}]) :: [String.t()]
  def lines(run) do
    for {repo, results} <- run, {key, result} <- results do
      "#{repo}: #{key}: #{if is_binary(result), do: result, else: inspect(result)}"
    end
  end

  # Design D2: the digest is the named repository's, whatever the path holds.
  defp no_checkout(repo, path, why, opts) do
    ctx = context(Keyword.merge(opts, root: path, repo: repo))
    text = "the steward passes no row of #{repo}: #{why}"

    if ctx.shadow do
      Shadow.escalated(ctx, "checkout", nil, nil, "would escalate (checkout)", text)
    else
      entry = %{key: "checkout:#{repo}:#{why}", kind: "checkout", text: text}
      added = Digest.add(opts[:root], ctx.now, entry, opts[:notify], repo)
      state = state(ctx.state_path)

      # The log row the health pass reads: once a day, and again when the cause changes.
      if added == :added or get_in(state, ["checkouts", repo]) != why do
        Audit.note(ctx, "result checkout: failed: #{text}")
        save!(ctx, Map.update(state, "checkouts", %{repo => why}, &Map.put(&1, repo, why)))
      end

      {"checkout", {:escalated, text}}
    end
  end

  @doc """
  One pass for the repository at `opts[:root]`; each action taken, failed
  or escalated. An action that ran is not taken again on the same row; one
  that failed is retried on a later pass. The state file (default: the
  stream's path with `.steward`) holds what was done, the tries and the
  day's spend.

  Options: `:root`, `:repo` (default the root's basename), `:stream`,
  `:policy`, `:log`, `:state`, `:now`, `:actions` (default
  `Lagrange.Loop.Steward.HostActions`), `:on_queue`, a function called
  once the queue of a pass is built, before its first action, 
  `:shadow`, true for a shadow pass, whose results are `{key, {:shadow,
  record}}`, the hold first when there is one, and `:carry`, the state a
  shadow pass starts from in place of the file's (`coding-loop/FR-623`).
  """
  @spec pass(keyword()) :: [result()]
  def pass(opts) do
    started = DateTime.utc_now()
    {opts, note} = if opts[:shadow] == true, do: shadow_log(opts), else: {opts, nil}
    {_state, results} = run_pass(opts)
    results = if note, do: [note | results], else: results
    passed(opts, started, results)
    results
  end

  # `coding-loop/FR-591`: every pass, held or not, leaves one `steward_pass`
  # event the watch judges the steward by. A database it cannot reach costs
  # the event, never the pass.
  defp passed(opts, started, results) do
    hold = Enum.find_value(results, fn {key, value} -> key == "paused" && hold(value) end)

    data = %{
      "started" => DateTime.to_iso8601(started),
      "ended" => DateTime.to_iso8601(DateTime.utc_now()),
      "shadow" => opts[:shadow] == true,
      "hold" => hold,
      "outcomes" => Enum.frequencies_by(results, &outcome(elem(&1, 1)))
    }

    data =
      if opts[:shadow] == true,
        do: data,
        else: Map.put(data, "host", Lagrange.Loop.HostCheck.read())

    Ash.create(
      Lagrange.Loop.Store.Event,
      %{repo_root: Path.expand(opts[:root]), kind: "steward_pass", data: data},
      action: :record
    )
  rescue
    e -> IO.puts(:stderr, "warning: the steward pass recorded no event: #{Exception.message(e)}")
  end

  defp hold(text) when is_binary(text), do: text
  defp hold(_shadow), do: "held"

  defp outcome({:error, _}), do: "failed"
  defp outcome({:escalated, _}), do: "escalated"
  defp outcome({:shadow, _}), do: "shadow"
  defp outcome(_done), do: "done"

  # As `pass/1`, with the state the pass ended in.
  defp run_pass(opts) do
    ctx = context(opts)
    held = held(ctx)
    if not ctx.shadow, do: stall(ctx)
    if not ctx.shadow and is_nil(held), do: land_handbacks(ctx)

    cond do
      # FR-497: a shadow names the hold and decides as if it were lifted.
      ctx.shadow -> decide(ctx, Shadow.held(ctx, held))
      held -> {opts[:carry], [{"paused", held}]}
      true -> decide(ctx, [])
    end
  end

  # A stall check that fails costs its item, never the pass.
  defp stall(ctx) do
    Stall.check(ctx.repo, Lagrange.Loop.Config.load(ctx.root), ctx.now)
  rescue
    e -> IO.puts(:stderr, "warning: the steward's stall check failed: #{Exception.message(e)}")
  end

  defp handbacks(ctx, how) do
    case Lagrange.Loop.HostProfile.load(ctx.root) do
      {:ok, profile} ->
        HandbackLand.check(
          ctx.root,
          profile.lane_reports,
          [
            config: Lagrange.Loop.Config.load(ctx.root),
            checkouts: Repository.loop_checkouts(ctx.repo),
            units: ctx.opts[:units],
            lane_launch: profile.lane_launch
          ] ++ how
        )

      _ ->
        []
    end
  end

  defp land_handbacks(ctx) do
    handbacks(ctx, Keyword.take(ctx.opts, [:land]))
  rescue
    e ->
      IO.puts(:stderr, "warning: the steward's hand-back landing failed: #{Exception.message(e)}")
  end

  defp decide(ctx, first) do
    read = if policy = ctx.opts[:read], do: {:ok, policy}, else: Policy.read(ctx.policy_path)

    case read do
      {:error, reason} when ctx.shadow ->
        why = "the policy #{ctx.policy_path} does not read: #{reason}"
        escalated = Shadow.escalated(ctx, "policy", nil, nil, "would allow nothing", why)
        {ctx.opts[:carry], first ++ [escalated]}

      {:error, reason} ->
        escalate(ctx, %{
          key: "policy:#{ctx.policy_path}:#{:erlang.phash2(reason)}",
          kind: "policy",
          text: "the policy #{ctx.policy_path} allows nothing: #{reason}"
        })

        {ctx.opts[:carry], [{"policy", {:error, reason}}]}

      {:ok, policy} ->
        {policy, refused} = refuse(policy, ctx)
        policy = %{policy | entries: policy.entries ++ delegated(ctx)}
        fetched = fetch(ctx) ++ backlog(ctx, policy)
        rows = Verdicts.read(ctx.stream)
        ctx = Map.merge(ctx, %{policy: policy, rows: rows, open: AskRules.open(rows)})

        candidates =
          for trigger <- triggers(ctx, rows) ++ drafts(ctx) ++ items(ctx, rows),
              entry <- Policy.matching(policy, ctx.repo, trigger),
              ctx.shadow or not closed?(entry, trigger, ctx),
              do: {entry, trigger}

        if candidates != [] and is_function(ctx.opts[:on_queue], 0), do: ctx.opts[:on_queue].()

        state = (ctx.shadow && ctx.opts[:carry]) || state(ctx.state_path)
        state = if ctx.shadow, do: state, else: promote(ctx, policy.entries, state)
        {state, resumed} = if ctx.shadow, do: {state, []}, else: holds(ctx, state)

        {state, results, _stop} =
          Enum.reduce(candidates, {state, [], nil}, fn
            _candidate, {_, _, stop} = acc when stop != nil -> acc
            candidate, {state, results, nil} -> consider(candidate, {state, results}, ctx)
          end)

        {state, first ++ refused ++ fetched ++ resumed ++ Enum.reverse(results)}
    end
  end

  # `verification/FR-9126`: the day is kept before the pass runs, so one that
  # fails is tried again the next day and not on every tick.
  defp backlog(ctx, policy) do
    today = Date.to_iso8601(DateTime.to_date(ctx.now))
    state = if ctx.shadow, do: %{}, else: state(ctx.state_path)
    days = state["backlog"] || %{}

    if ctx.shadow or ctx.repo not in (policy[:backlog] || []) or days[ctx.repo] == today or
         HandbackLand.landing?(ctx.root) do
      []
    else
      save!(ctx, Map.put(state, "backlog", Map.put(days, ctx.repo, today)))

      opts =
        [config: Lagrange.Loop.Config.load(ctx.root)] ++ Keyword.take(ctx.opts, [:ship, :notify])

      %{archived: archived, open: open} = Backlog.run(ctx.root, ctx.repo, ctx.now, opts)
      [{"backlog", "archived #{length(archived)}, #{length(open)} finished stay open"}]
    end
  rescue
    e ->
      text = "the daily backlog pass failed: " <> Exception.message(e)
      escalate(ctx, %{key: "backlog failed", kind: "backlog", text: text})
      [{"backlog", {:error, text}}]
  end

  # `coding-loop/FR-10468`: each open `delegate` ledger entry of the repository
  # answers the asks of its shape (the key) with its text.
  defp delegated(ctx) do
    Lagrange.Loop.Store.LedgerEntry
    |> Ash.Query.for_read(:in_repo, %{repo_root: ctx.root})
    |> Ash.Query.filter(kind == "delegate" and state == "open")
    |> Ash.read!()
    |> Enum.map(fn entry ->
      %{
        id: "delegate:" <> entry.key,
        action: :answer,
        repo: ctx.repo,
        trigger: %{"row" => ["ask"], "shape" => [entry.key]},
        limits: [answer: entry.text]
      }
    end)
  end

  # FR-1612: an entry whose action needs a verb the host lacks takes no
  # trigger; its refusal is said once a day, and by every shadow pass.
  defp refuse(policy, ctx) do
    lacks = lacks(ctx)
    {refused, kept} = Enum.split_with(policy.entries, &lacking(&1, lacks))

    said =
      refused
      |> Enum.map(fn entry ->
        {verb, why} = lacking(entry, lacks)

        text =
          "policy entry #{entry.id} needs #{verb}, which this host lacks (#{why}); " <>
            "it takes no trigger"

        refused(ctx, entry, verb, text)
      end)
      |> Enum.reject(&is_nil/1)

    {%{policy | entries: kept}, said}
  end

  defp refused(%{shadow: true} = ctx, entry, _verb, text),
    do: Shadow.escalated(ctx, "refused:" <> entry.id, nil, nil, "would refuse", text)

  defp refused(ctx, entry, verb, text) do
    entry = %{key: "refused:#{entry.id}:#{verb}", kind: "refused", text: text}

    case escalate(ctx, entry) do
      :added -> {entry.key, {:escalated, text}}
      :listed -> nil
    end
  end

  defp lacks(ctx) do
    actions = if ctx.shadow, do: ctx.opts[:actions] || HostActions, else: ctx.actions

    if Code.ensure_loaded?(actions) and function_exported?(actions, :lacks, 1),
      do: actions.lacks(ctx.opts),
      else: %{}
  end

  defp lacking(entry, lacks) do
    with verb when verb != nil <- needs(entry),
         why when is_binary(why) <- lacks[verb],
         do: {verb, why},
         else: (_ -> nil)
  end

  defp needs(%{action: :answer, limits: limits}) do
    if not is_binary(limits[:answer]) and List.wrap(limits[:options]) != [], do: :choose
  end

  defp needs(_entry), do: nil

  # FR-621: the home repository's hold, or one of no repository,
  # stops every pass of a run; another's stops its own.
  defp held(%{home: root, root: root}), do: Pause.held(root)

  defp held(ctx) do
    case Pause.held(ctx.home) do
      nil -> Pause.held(ctx.root)
      text -> "#{Repository.name(ctx.home)}, where the run starts: #{text}"
    end
  end

  # FR-620: an act pass judges what the checkout's mirror holds; a
  # fetch that fails is named and the pass goes on with what the checkout has.
  defp fetch(%{shadow: true}), do: []

  defp fetch(ctx) do
    with true <- Repository.origin?(ctx.root),
         {:error, {_status, out}} <- Git.run(ctx.root, ["fetch", "--quiet", "origin"]) do
      [{"fetch:" <> ctx.repo, {:error, String.trim(out)}}]
    else
      _ -> []
    end
  end

  defp context(opts) do
    root = Keyword.fetch!(opts, :root)
    stream = opts[:stream] || Verdicts.path()
    shadow = opts[:shadow] == true

    %{
      shadow: shadow,
      root: root,
      home: opts[:home] || root,
      repo: opts[:repo] || Repository.name(root),
      stream: stream,
      state_path: opts[:state] || stream <> ".steward",
      policy_path: Policy.path(opts),
      log: if(opts[:no_log], do: nil, else: Audit.path(opts)),
      now: opts[:now] || DateTime.utc_now(),
      # FR-497: a shadow's verbs never reach the actions module.
      actions: if(shadow, do: Shadow, else: opts[:actions] || HostActions),
      opts: opts
    }
  end

  # The repository's rows the steward may act on: never its own.
  defp triggers(ctx, rows),
    do: Enum.filter(rows, &(&1["row"] != "steward" and &1["repo"] == ctx.repo))

  # FR-593: the open drafts, rows of this pass only, read when an entry takes them.
  defp drafts(ctx) do
    wanted =
      Enum.any?(ctx.policy.entries, fn entry ->
        entry.repo == ctx.repo and "draft" in List.wrap(entry.trigger["row"])
      end)

    if wanted, do: Drafts.rows(ctx.root, ctx.repo), else: []
  end

  # coding-loop/FR-2262: the open `run_ended` and `orphaned` items of the loop
  # repositories the repository's ask rows name, read when an entry takes them.
  defp items(ctx, rows) do
    if Enum.any?(
         ctx.policy.entries,
         &(&1.repo == ctx.repo and "item" in List.wrap(&1.trigger["row"]))
       ),
       do:
         AskRules.items(
           ctx.repo,
           for(r <- rows, r["repo"] == ctx.repo, is_binary(r["root"]), uniq: true, do: r["root"])
         ),
       else: []
  end

  defp consider({entry, trigger}, {state, results}, ctx) do
    key = entry.id <> "|" <> trigger["id"]

    cond do
      Map.has_key?(state["done"], key) and ctx.shadow ->
        why = "done earlier: #{state["done"][key]}"
        rec = Shadow.record(ctx, key, entry, trigger, %{kind: :skip, outcome: "skip", why: why})
        {state, [rec | results], nil}

      Map.has_key?(state["done"], key) ->
        {state, results, nil}

      taker = taken_by(entry, trigger, state, ctx) ->
        go_on(skip(entry, trigger, key, "taken by #{taker}", {state, results}, ctx))

      # FR-367: the pause and the caps are read before every action.
      held = not ctx.shadow and held(ctx) ->
        {state, [{"paused", held} | results], :paused}

      capped = Budget.capped(ctx.policy.caps, state, ctx.now) ->
        {state, [stopped(entry, trigger, capped, ctx) | results], :cap}

      Budget.thrash?(state, key, ctx.rows, trigger) ->
        text =
          "stopped: #{entry.action} on #{trigger["id"]} was taken three times with no new " <>
            "row since; the steward takes it no more"

        go_on(escalated(entry, key, "thrash", text, trigger, state, results, ctx))

      # FR-1613: an entry whose action keeps failing one way waits as a whole.
      until = Budget.backoff(state, entry.id, ctx.now) ->
        backing_off(entry, trigger, key, until, {state, results}, ctx)

      true ->
        go_on(
          case denied(entry, trigger, ctx) || own_work(entry, trigger, state, ctx) ||
                 rule_gate(entry, trigger, state, ctx) || check(entry, trigger, ctx) do
            {:ok, call} ->
              if trial?(entry, state, ctx),
                do: trial(entry, trigger, key, state, results, ctx),
                else: act(entry, trigger, key, call, state, results, ctx)

            {:skip, why} ->
              skip(entry, trigger, key, why, {state, results}, ctx)

            {:escalate, kind, text} ->
              escalated(entry, key, kind, text, trigger, state, results, ctx)
          end
        )
    end
  end

  # FR-1881: the first entry, in policy order, whose action ran on the trigger.
  defp taken_by(entry, trigger, state, ctx) do
    Enum.find_value(ctx.policy.entries, fn other ->
      done = state["done"][other.id <> "|" <> trigger["id"]]
      if other.id != entry.id and acted?(done), do: other.id
    end)
  end

  defp acted?(done),
    do: is_binary(done) and done != "escalated" and not String.starts_with?(done, "skipped: ")

  defp stopped(entry, trigger, capped, %{shadow: true} = ctx) do
    Shadow.escalated(ctx, "cap", entry, trigger, "would stop at its cap", capped)
  end

  defp stopped(_entry, _trigger, capped, ctx) do
    escalate(ctx, %{key: "cap:#{Budget.day(ctx.now)}", kind: "budget", text: capped})
    {"cap", {:escalated, capped}}
  end

  defp go_on({state, results}), do: {state, results, nil}

  defp backing_off(entry, trigger, key, until, {state, results}, %{shadow: true} = ctx) do
    why = "entry #{entry.id} backs off until #{DateTime.to_iso8601(until)}"
    rec = Shadow.record(ctx, key, entry, trigger, %{kind: :skip, outcome: "skip", why: why})
    {state, [rec | results], nil}
  end

  defp backing_off(_entry, _trigger, _key, _until, {state, results}, _ctx),
    do: {state, results, nil}

  # FR-368: the fixed deny list, whatever the policy allows.
  defp denied(entry, trigger, ctx) do
    with {kind, text} <- Deny.denied(entry.action, trigger, ctx.root),
         do: {:escalate, kind, text}
  end

  # FR-366: never land, approve or deploy what the steward wrote; checked
  # before the action's own preconditions, so no verb of it runs.
  defp own_work(entry, trigger, state, ctx) do
    case Authorship.own_work(entry.action, trigger, ctx.root, state["started"]) do
      nil ->
        nil

      why ->
        {:escalate, "own work",
         "the steward will not #{entry.action} its own work (#{why}); " <>
           "the orchestrator or person decides #{trigger["id"]}"}
    end
  end

  # The runner's checks before any verb runs; the verb as a function of the
  # action's context when they hold.
  defp check(%{action: :land}, trigger, ctx) do
    cond do
      not green?(trigger, ["precommit", "prepush"]) ->
        {:escalate, "precondition",
         "land needs a green precommit or prepush row; #{trigger["id"]} is not one"}

      Authorship.branches(trigger) == [] ->
        {:escalate, "precondition", "the green row #{trigger["id"]} names no branches to land"}

      true ->
        {:ok, &ctx.actions.land(trigger, &1)}
    end
  end

  defp check(%{action: :converge} = entry, trigger, ctx) do
    listed = List.wrap(entry.limits[:roles])

    case ctx.actions.converge_check(trigger, action_ctx(ctx, entry)) do
      {:ok, %{roles: roles} = check} ->
        case roles -- listed do
          [] ->
            {:ok, &ctx.actions.converge(trigger, &1)}

          outside ->
            {:escalate, "outside the policy",
             "a converge of #{check[:host]} would change #{Enum.join(outside, ", ")}, " <>
               "which entry #{entry.id} does not list (it lists #{Enum.join(listed, ", ")}): " <>
               "#{check[:diff]}"}
        end

      {:error, reason} ->
        {:escalate, "precondition", "the converge check failed: #{inspect_reason(reason)}"}
    end
  end

  defp check(%{action: :deploy}, trigger, ctx) do
    if green?(trigger, ["prepush"]) and is_binary(trigger["commit"]),
      do: {:ok, &ctx.actions.deploy(trigger, &1)},
      else:
        {:escalate, "precondition",
         "a staging deploy needs a green prepush row of a commit; #{trigger["id"]} is not one"}
  end

  defp check(%{action: :rerun}, trigger, ctx) do
    if trigger["row"] == "classified" or trigger["status"] in ["red", "lost"],
      do: {:ok, &ctx.actions.rerun(trigger, &1)},
      else: {:escalate, "precondition", "a rerun needs a red, lost or classified row"}
  end

  defp check(%{action: :close} = entry, trigger, ctx), do: rule_check(entry, trigger, ctx)

  defp check(%{action: :answer} = entry, trigger, ctx) do
    cond do
      rule?(entry) ->
        rule_check(entry, trigger, ctx)

      trigger["row"] not in ["ask", "seat_below_target"] or not is_binary(trigger["run"]) ->
        {:escalate, "precondition", "an answer needs an ask row of a run"}

      is_binary(text = entry.limits[:answer]) ->
        {:ok, &ctx.actions.answer(trigger, text, &1)}

      (options = List.wrap(entry.limits[:options])) != [] ->
        {:ok, &choose_and_answer(ctx, trigger, options, &1)}

      true ->
        {:escalate, "precondition", "entry #{entry.id} lists no answer and no options"}
    end
  end

  # FR-594: a draft row is approved only by the fixed rule.
  defp check(%{action: :approve} = entry, %{"row" => "draft"} = trigger, ctx) do
    ratio = entry.limits[:duplicate_ratio] || @duplicate_ratio

    with :ok <- Drafts.rule(ctx.root, trigger["change"], ratio),
         do: {:ok, &ctx.actions.approve(trigger, &1)}
  end

  defp check(%{action: :approve}, trigger, ctx) do
    if is_binary(trigger["change"]),
      do: {:ok, &ctx.actions.approve(trigger, &1)},
      else: {:escalate, "precondition", "an approval needs a row naming a change"}
  end

  # The model's answer must be one of the options the policy lists.
  defp choose_and_answer(ctx, trigger, options, actx) do
    case ctx.actions.choose(trigger, options, actx) do
      {:ok, pick, usage} ->
        if pick in options do
          with {:ok, done} <- ctx.actions.answer(trigger, pick, actx),
               do: {:ok, Map.update(done, :usage, usage, &add_usage(&1, usage))}
        else
          {:escalate, "outside the policy",
           "the model chose #{inspect(pick)}, which is none of #{Enum.join(options, ", ")}"}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp rule?(entry), do: is_binary(entry.limits[:rule])

  # An act pass drops the closed asks of a rule before it reads a hold or a cap
  # for them: the stream keeps every ask it ever held.
  defp closed?(entry, trigger, ctx),
    do: rule?(entry) and trigger["row"] == "ask" and trigger["id"] not in ctx.open

  # FR-1653: a rule takes only an open ask of a run, within the day's answer
  # cap and its per-run count.
  defp rule_gate(entry, trigger, state, ctx) do
    run = trigger["run"]

    cond do
      not rule?(entry) ->
        nil

      trigger["row"] == "item" and entry.action == :close ->
        nil

      trigger["row"] != "ask" or not is_binary(run) ->
        {:skip, "a rule takes an ask row of a run, or an item row for a close"}

      closed?(entry, trigger, ctx) ->
        {:skip, "the ask is closed, or a later ask of its run replaced it"}

      held = entry.limits[:rule] == "waits_on_change" && get_in(state, ["waits", run]) ->
        {:skip, "the run is held until #{held["change"]} lands"}

      capped =
          not trial?(entry, state, ctx) &&
            Budget.answers_capped(ctx.policy.caps, state, ctx.now, ctx.repo) ->
        if not ctx.shadow,
          do:
            escalate(ctx, %{key: "answers:#{Budget.day(ctx.now)}", kind: "budget", text: capped})

        {:skip, capped}

      (n = Budget.run_answers(state, entry.id, run)) >= (entry.limits[:per_run] || @per_run) ->
        {:escalate, "per run",
         "rule #{entry.limits[:rule]} of entry #{entry.id} answered run #{run} #{n} times; " <>
           "the orchestrator decides its next ask"}

      true ->
        nil
    end
  end

  defp rule_check(entry, trigger, ctx) do
    rule = entry.limits[:rule]

    case {entry.action, AskRules.decide(rule, trigger, ctx.rows, ctx.root)} do
      {:answer, {:answer, text}} ->
        {:ok, &ctx.actions.answer(trigger, text, &1)}

      {:answer, {:hold, change, text}} ->
        {:ok,
         fn actx ->
           with {:ok, done} <- ctx.actions.answer(trigger, text, actx),
                do: {:ok, Map.put(done, :hold, change)}
         end}

      {:close, {:close, why}} ->
        if Code.ensure_loaded?(ctx.actions) and function_exported?(ctx.actions, :close, 3),
          do: {:ok, &ctx.actions.close(trigger, why, &1)},
          else:
            {:escalate, "precondition", "the steward's actions on this host cannot close an ask"}

      _ ->
        {:skip, "rule #{rule} does not hold for this ask"}
    end
  end

  defp skip(entry, trigger, key, why, {state, results}, %{shadow: true} = ctx) do
    rec = Shadow.record(ctx, key, entry, trigger, %{kind: :skip, outcome: "skip", why: why})
    {state, [rec | results]}
  end

  defp skip(_entry, _trigger, _key, _why, acc, _ctx), do: acc

  # coding-loop/FR-2262: an item close counts against no answer cap.
  defp counted(state, entry, trigger, ctx) do
    if rule?(entry) and is_binary(trigger["run"]),
      do:
        state
        |> Budget.spend(ctx.now, %{answers: 1}, ctx.repo)
        |> Budget.answered(entry.id, trigger["run"]),
      else: state
  end

  # FR-1655: a rule entry acts only after one pass of its own in shadow.
  defp trial?(entry, state, ctx),
    do: not ctx.shadow and rule?(entry) and get_in(state, ["rules", entry.id, "live"]) == nil

  defp trial(entry, trigger, key, state, results, ctx) do
    shadow = %{ctx | actions: Shadow}

    result =
      case check(entry, trigger, shadow) do
        {:ok, call} -> run(call, action_ctx(ctx, entry), Policy.timeout_ms(ctx.policy))
        other -> {:error, inspect(other)}
      end

    rec = Shadow.acted(ctx, key, entry, trigger, result)
    was = get_in(state, ["rules", entry.id]) || %{"sig" => sig(entry)}

    was =
      case result do
        {:ok, _} ->
          Map.update(
            was,
            "tried",
            [trigger["id"]],
            &Enum.take(Enum.uniq(&1 ++ [trigger["id"]]), -20)
          )

        {:error, reason} ->
          text =
            "rule entry #{entry.id} stays in shadow: its trial failed with #{inspect_reason(reason)}"

          escalate(ctx, %{key: "trial:#{entry.id}:#{sig(entry)}", kind: "promotion", text: text})
          Map.put(was, "held", inspect_reason(reason))
      end

    state = rule_state(state, entry.id, was)
    save!(ctx, state)
    {state, [rec | results]}
  end

  defp promote(ctx, entries, state) do
    promoted =
      Enum.reduce(entries, state, fn entry, state ->
        was = get_in(state, ["rules", entry.id]) || %{}

        cond do
          not rule?(entry) ->
            state

          was["sig"] != sig(entry) ->
            rule_state(state, entry.id, %{"sig" => sig(entry), "tried" => []})

          was["live"] != nil or (was["tried"] || []) == [] or was["held"] != nil ->
            state

          true ->
            text =
              "rule entry #{entry.id} goes live: its shadow pass decided " <>
                "#{length(was["tried"])} ask(s) and none failed"

            escalate(ctx, %{
              key: "promoted:#{entry.id}:#{was["sig"]}",
              kind: "promoted",
              text: text
            })

            rule_state(state, entry.id, Map.put(was, "live", DateTime.to_iso8601(ctx.now)))
        end
      end)

    if promoted != state, do: save!(ctx, promoted)
    promoted
  end

  defp rule_state(state, id, rule),
    do: Map.update(state, "rules", %{id => rule}, &Map.put(&1, id, rule))

  defp sig(entry),
    do: {entry.action, entry.repo, entry.trigger, entry.limits} |> :erlang.phash2() |> to_string()

  # FR-497: the would-be action is done and its model usage spent
  # in this pass's memory only.
  defp act(entry, trigger, key, call, state, results, %{shadow: true} = ctx) do
    case run(call, action_ctx(ctx, entry), Policy.timeout_ms(ctx.policy)) do
      {:escalate, kind, text} ->
        escalated(entry, key, kind, text, trigger, state, results, ctx)

      result ->
        rec = Shadow.acted(ctx, key, entry, trigger, result)
        {Shadow.remember(state, key, result, trigger, ctx), [rec | results]}
    end
  end

  defp act(entry, trigger, key, call, state, results, ctx) do
    attempt = Budget.tries(state, key, ctx.rows, trigger)
    seat = seat(trigger)
    fields = %{what: "on #{trigger["id"]}#{seat}", evidence: "trigger row #{trigger["id"]}"}
    Audit.row(ctx, "start", entry, trigger, Map.put(fields, :attempt, attempt + 1))

    result = run(call, action_ctx(ctx, entry), Policy.timeout_ms(ctx.policy))

    row =
      &Audit.row(ctx, "result", entry, trigger, %{what: &1, evidence: &2, attempt: attempt + 1})

    case result do
      {:ok, done} ->
        row.("ok: #{done.result}#{seat}", done.command)

        state =
          state
          |> put_in(["done", key], done.result)
          |> Map.update!("started", &Enum.uniq(&1 ++ List.wrap(done[:started])))
          |> Budget.spend(ctx.now, done[:usage])
          |> Budget.succeeded(entry.id)
          |> counted(entry, trigger, ctx)
          |> hold(done[:hold], entry, trigger, ctx)

        save!(ctx, state)
        {state, [{key, done.result} | results]}

      {:escalate, kind, text} ->
        row.("escalated: #{text}", fields.evidence)
        escalated(entry, key, kind, text, trigger, state, results, ctx)

      # FR-1882: another decider was first; nothing to retry or back off.
      {:error, "already decided by " <> _ = reason} ->
        skipped = "skipped: " <> reason
        row.(skipped, fields.evidence)
        state = put_in(state, ["done", key], skipped)
        save!(ctx, state)
        {state, [{key, skipped} | results]}

      {:error, reason} ->
        row.("failed: #{inspect_reason(reason)}", fields.evidence)
        state = Budget.tried(state, key, ctx.rows, trigger, attempt + 1)
        state = back_off(entry, trigger, inspect_reason(reason), state, ctx)
        save!(ctx, state)
        {state, [{key, {:error, reason}} | results]}
    end
  end

  # FR-1879: the hold of a run the rule `waits_on_change` answered.
  defp hold(state, nil, _entry, _trigger, _ctx), do: state

  defp hold(state, change, entry, trigger, ctx) do
    run = trigger["run"]

    held = %{
      "change" => change,
      "entry" => entry.id,
      "ask" => trigger,
      "at" => DateTime.to_iso8601(ctx.now)
    }

    step(ctx, "hold", run, held, "hold #{run} waits #{change}")
    Map.update(state, "waits", %{run => held}, &Map.put(&1, run, held))
  end

  # FR-1879: each held run of this repository is resumed once its change has
  # landed, dropped once its run closed, and escalated once as `stale_hold`
  # past the entry's `hold_days`.
  defp holds(ctx, state) do
    {after_holds, results} =
      state
      |> Map.get("waits", %{})
      |> Enum.filter(fn {_run, held} -> held["ask"]["repo"] == ctx.repo end)
      |> Enum.reduce({state, []}, fn {run, held}, acc -> hold_step(ctx, run, held, acc) end)

    if after_holds != state, do: save!(ctx, after_holds)
    {after_holds, Enum.reverse(results)}
  end

  defp hold_step(ctx, run, held, {state, results}) do
    change = held["change"]
    entry = Enum.find(ctx.policy.entries, &(&1.id == held["entry"]))
    ask = latest_ask(ctx.rows, run) || held["ask"]

    cond do
      entry == nil ->
        {state, results}

      closed_run?(ctx.rows, run) ->
        step(ctx, "dropped", run, held, "dropped #{run} held on #{change}: the run closed")
        {unhold(state, run), [{"dropped:" <> run, "dropped"} | results]}

      AskRules.landed?(ctx.root, change, ask["root"]) ->
        resume(ctx, entry, run, {held, ask}, {state, results})

      held["stale"] ->
        {state, results}

      DateTime.diff(ctx.now, held_at(held, ctx.now)) >
          (entry.limits[:hold_days] || @hold_days) * 86_400 ->
        text = "stale #{run} #{change}: held since #{held["at"]} and #{change} has not landed"
        step(ctx, "stale_hold", run, held, text)
        state = put_in(state, ["waits", run, "stale"], true)
        {state, [{"stale_hold:" <> run, {:escalated, text}} | results]}

      true ->
        {state, results}
    end
  end

  defp resume(ctx, entry, run, {held, ask}, {state, results}) do
    per_run = entry.limits[:per_run] || @per_run

    cond do
      capped = Budget.answers_capped(ctx.policy.caps, state, ctx.now, ctx.repo) ->
        escalate(ctx, %{key: "answers:#{Budget.day(ctx.now)}", kind: "budget", text: capped})
        {state, results}

      (n = Budget.run_answers(state, entry.id, run)) >= per_run ->
        text =
          "#{held["change"]} landed, but rule waits_on_change of entry #{entry.id} answered run " <>
            "#{run} #{n} times; the orchestrator resumes it"

        escalate(ctx, %{key: "per run:#{run}:#{ask["id"]}", kind: "per run", text: text})
        {unhold(state, run), [{"resume:" <> run, {:escalated, text}} | results]}

      true ->
        answer_resume(ctx, entry, run, {held, ask}, {state, results})
    end
  end

  defp answer_resume(ctx, entry, run, {held, ask}, {state, results}) do
    text = AskRules.resumed(held["change"])
    fields = %{what: "resume on #{ask["id"]}", evidence: "hold of #{run}", attempt: "resume"}
    Audit.row(ctx, "start", entry, ask, fields)
    call = &ctx.actions.answer(ask, text, &1)

    case run(call, action_ctx(ctx, entry), Policy.timeout_ms(ctx.policy)) do
      {:ok, done} ->
        Audit.row(ctx, "result", entry, ask, %{fields | what: "ok: #{done.result}"})
        step(ctx, "resume", run, held, "resume #{run} #{held["change"]} landed")

        state =
          state
          |> unhold(run)
          |> Budget.spend(ctx.now, %{answers: 1}, ctx.repo)
          |> Budget.answered(entry.id, run)

        {state, [{"resume:" <> run, done.result} | results]}

      # FR-1882: another decider answered the run; the hold has nothing left to resume.
      {:error, "already decided by " <> _ = reason} ->
        skipped = "skipped: " <> reason
        Audit.row(ctx, "result", entry, ask, %{fields | what: skipped})
        step(ctx, "dropped", run, held, "dropped #{run} held on #{held["change"]}: #{reason}")
        {unhold(state, run), [{"resume:" <> run, skipped} | results]}

      other ->
        Audit.row(ctx, "result", entry, ask, %{fields | what: "failed: #{inspect_reason(other)}"})
        {state, [{"resume:" <> run, {:error, other}} | results]}
    end
  end

  # FR-1880: one digest row per step of a hold, naming the run, the change and the ask.
  defp step(ctx, kind, run, held, text) do
    ask = held["ask"]["id"]

    escalate(ctx, %{
      key: "#{kind}:#{run}:#{ask}",
      kind: kind,
      text: "#{text} (ask #{ask})",
      trigger: ask
    })
  end

  defp unhold(state, run), do: Map.update(state, "waits", %{}, &Map.delete(&1, run))

  defp latest_ask(rows, run),
    do: rows |> Enum.filter(&(&1["row"] == "ask" and &1["run"] == run)) |> List.last()

  defp closed_run?(rows, run) do
    rows
    |> Enum.filter(&(&1["run"] == run and &1["row"] in ["ask", "closed"]))
    |> List.last(%{})
    |> Map.get("row") == "closed"
  end

  defp held_at(held, now) do
    case DateTime.from_iso8601(held["at"] || "") do
      {:ok, at, _} -> at
      _ -> now
    end
  end

  # FR-563: a refill names the seat, the cause and the slots it fills.
  defp seat(%{"row" => "seat_below_target"} = t) do
    slots = if t["slots"] == 1, do: "1 slot", else: "#{t["slots"]} slots"
    " (seat #{t["seat"]}, cause #{t["cause"]}, #{slots})"
  end

  defp seat(_trigger), do: ""

  defp back_off(entry, trigger, reason, state, ctx) do
    case Budget.failed(state, entry.id, trigger["id"], reason, ctx.now) do
      {state, nil} ->
        state

      {state, until} ->
        text =
          "entry #{entry.id} failed on its last #{length(state["failing"][entry.id]["triggers"])} " <>
            "triggers with: #{reason}; it takes no trigger until #{DateTime.to_iso8601(until)}"

        key = "backoff:#{entry.id}:#{:erlang.phash2(reason)}"
        escalate(ctx, %{key: key, kind: "backoff", text: text})
        state
    end
  end

  # FR-367: an action past the policy's timeout is ended and fails.
  defp run(call, actx, timeout) do
    task =
      Task.async(fn ->
        try do
          call.(actx)
        rescue
          error -> {:error, Exception.message(error)}
        catch
          kind, reason -> {:error, Exception.format_banner(kind, reason)}
        end
      end)

    case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      {:exit, reason} -> {:error, "the action exited: #{inspect(reason)}"}
      nil -> {:error, "timed out after #{timeout} ms"}
    end
  end

  defp escalated(entry, key, kind, text, trigger, state, results, %{shadow: true} = ctx) do
    rec = Shadow.escalated(ctx, key, entry, trigger, "would escalate (#{kind})", text)
    {put_in(state, ["done", key], "escalated"), [rec | results]}
  end

  defp escalated(_entry, key, kind, text, trigger, state, results, ctx) do
    escalate(ctx, %{key: key, kind: kind, text: text, trigger: trigger["id"]})
    state = put_in(state, ["done", key], "escalated")
    save!(ctx, state)
    {state, [{key, {:escalated, text}} | results]}
  end

  defp escalate(ctx, entry), do: Digest.add(ctx.root, ctx.now, entry, ctx.opts[:notify])

  defp action_ctx(ctx, entry), do: %{root: ctx.root, repo: ctx.repo, entry: entry, opts: ctx.opts}

  defp green?(row, gates),
    do: row["row"] == "verdict" and row["gate"] in gates and Verdicts.passed?(row)

  defp add_usage(a, b),
    do: %{
      turns: (a[:turns] || 0) + (b[:turns] || 0),
      tokens: (a[:tokens] || 0) + (b[:tokens] || 0)
    }

  defp inspect_reason(reason) when is_binary(reason), do: reason
  defp inspect_reason(reason), do: inspect(reason)

  @doc """
  The steward's state at `path`: `done` (row key to what was done), `tries`,
  `started` (the branches its sessions made), `spend` (turns and tokens
  of the UTC day) and `waits` (each run the rule `waits_on_change` holds).
  """
  @spec state(Path.t()) :: map()
  def state(path) do
    blank = %{"done" => %{}, "tries" => %{}, "started" => [], "spend" => %{}, "waits" => %{}}

    with {:ok, text} <- File.read(path),
         {:ok, %{} = s} <- JSON.decode(text) do
      Map.merge(blank, s)
    else
      _ -> blank
    end
  end

  defp save!(ctx, state), do: VerdictReact.save!(ctx.state_path, state)
end
