defmodule Lagrange.Loop.Staging do
  @moduledoc """
  The staging deploy (`coding-loop/FR-045`, `coding-loop/FR-046`). Each
  watch tick passes the base head here; with `loop: [staging: [host:]]`
  set and the head stable, it runs `mix host.deploy --host HOST --json`
  as the runner in a clean scratch worktree at the head, then each
  `smoke:` command, and on success moves `refs/deploy/staging` to the
  head and tags it `staging-YYYY-MM-DD-N` with the release's digest, the
  changes landed since the previous deploy and each smoke's exit; both
  are pushed only with `push: true`.

  With `staging: [deploy: ARGV]` it runs ARGV there instead
  (`coding-loop/FR-309`): exit 0 deploys, the digest is the output's last
  line `digest VALUE` or `none`, and a failure never rolls back.

  With `staging: [release: [row:, dir:]]` it runs the release build, then
  `sudo -n /usr/local/sbin/lagrange-serve ROW DIR` on the worktree's `dir`
  (`coding-loop/FR-398`): the digest is the head, a failed build or install
  holds staging and never rolls back (`coding-loop/FR-399`).

  The head is stable when no hold `staging` or `all` is set, no revert or
  landing is in progress, something landed since the ref, no landing
  came within `quiet_minutes`, and `prepush` passed on its tree: read
  from the verdict record, or run in the scratch worktree and recorded.
  The scratch worktree is prepared as a loop worktree is before that run;
  a failed preparation, or a run that names no failing step, records no
  verdict and waits, retried after a backoff (`coding-loop/FR-320`).

  A failure leaves the ref unchanged. Exit 1 means the cutover failed and
  the previous release still serves, so nothing rolls back; exit 3 or a
  failed smoke means the new release serves, so `mix host.rollback` runs.
  Every failure sets the hold `staging`, which stops staging deploys and
  nothing else, and opens one item for the orchestrator with the failing
  step, its output's last lines and the rollback's result.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.Verdicts
  alias Lagrange.Loop.{Gate, Git, HostProfile, Inbox, Worktree}
  alias Lagrange.Loop.Store.{Event, Hold, Loop}

  @ref "refs/deploy/staging"
  @serve ["sudo", "-n", "/usr/local/sbin/lagrange-serve"]
  @gate "prepush"
  @hold "staging"
  @tail 20
  @backoff 5
  @backoff_cap 60

  @type result ::
          :off
          | {:waiting, String.t()}
          | {:deployed, %{commit: String.t()}}
          | {:failed, %{commit: String.t(), step: String.t()}}

  @doc """
  Deploys `head` to the staging host of `config` when it is stable.
  Options: `:now`, `:cmd` (`fn argv, dir, env -> {output, status} end`,
  the commands the deploy and the scratch worktree's preparation run),
  `:grade` (`fn dir -> Gate.check() end`, the `prepush` run on a head the
  verdict record does not hold; by default routed to the seat that finishes
  first, `coding-loop/FR-729`, and to the host profile's `verify_host`). That
  `prepush` runs in a process of its own, one per candidate: the tick
  returns `{:waiting, "prepush runs on SHORTSHA"}` and a later tick reads its
  verdict. `:check` (the 4-arity gate check, default `Gate.check/4`) and
  `:profile` (the host profile, default `HostProfile.load/1` of `root`) shape
  the default grade. `:scope` (the `systemd-run` that runs that
  `prepush` in a scope unit of its own, `deployment/FR-349`), `:base`,
  `:worktrees` and `:served?` (a boolean or a 0-arity function: whether
  this machine has `lagrange-serve`; with `release:` set and none, the
  tick is `:off`, `coding-loop/FR-1987`).
  """
  @spec tick(Path.t(), String.t(), keyword(), keyword()) :: result()
  def tick(root, head, config, opts \\ []) do
    staging = config[:staging] || []

    host = staging[:host]

    cond do
      is_nil(host) ->
        :off

      staging[:release] && not served?(opts) ->
        :off

      true ->
        now = opts[:now] || DateTime.utc_now()

        with :ok <- stable(root, head, staging, now, opts[:out_of_turn] == true),
             :ok <- prepush(root, head, Keyword.put(opts, :now, now)) do
          deploy(root, head, host, staging, Keyword.merge(opts, now: now, push: config[:push]))
        else
          {:wait, reason} -> {:waiting, reason}
        end
    end
  end

  defp served?(opts) do
    case Keyword.get(opts, :served?) do
      nil -> File.exists?(List.last(@serve))
      fun when is_function(fun, 0) -> fun.()
      bool -> bool
    end
  end

  @doc """
  The deploy out of turn (`coding-loop/FR-045`): `deploy --staging` for `by`, the
  person or the orchestrator, at the base head. It runs the stability rule of
  `tick/4` without the quiet window, so a hold, a revert, a landing in progress,
  an unchanged base and a head not green on `prepush` still refuse it, as
  `{:waiting, reason}`; the tag names `by`. `:off` when no host is set.
  Options as `tick/4`.
  """
  @spec call(Path.t(), String.t(), keyword()) :: result()
  def call(root, by, opts \\ []) do
    base = opts[:base] || Gatehouse.Base.ref(root)
    head = Git.run!(root, ["rev-parse", base <> "^{commit}"])
    config = Lagrange.Loop.Config.load(root)

    tick(root, head, config, Keyword.merge(opts, base: base, by: by, out_of_turn: true))
  end

  @doc """
  Stages the commit of a green `prepush` row of the verdict stream
  (`coding-loop/FR-361`), whether or not the row is watched: with
  `staging: [deploy: ARGV]` set and no hold, it runs the deploy command once
  for that commit and appends a `serve` verdict row naming it. The commit
  must be on the base, no older than the staged one and not staged yet, so a
  late row and the watch tick never deploy one commit twice. A failed deploy
  sets the hold `staging` and opens an item as `coding-loop/FR-046` says.
  Options as `tick/4`; `:base` defaults to `main`.
  """
  @spec from_verdict(Path.t(), map(), keyword()) ::
          :off | {:waiting, String.t()} | {:deployed, map()} | {:failed, map()}
  def from_verdict(root, row, opts \\ []) do
    config = Lagrange.Loop.Config.load(root)
    staging = config[:staging] || []
    commit = row["commit"]

    cond do
      is_nil(staging[:deploy]) ->
        :off

      row["gate"] != @gate or not Lagrange.Loop.Verdicts.passed?(row) or not is_binary(commit) ->
        {:waiting, "the row is not a green #{@gate} row of a commit"}

      true ->
        :global.trans({{__MODULE__, root}, self()}, fn ->
          staged(root, commit, config, opts)
        end)
    end
  end

  defp staged(root, commit, config, opts) do
    base = opts[:base] || "main"
    deployed = Git.commit(root, @ref)

    cond do
      not ancestor?(root, commit, base) ->
        {:waiting, "#{short(commit)} is not on #{base}"}

      deployed == commit ->
        {:waiting, "#{short(commit)} is already staged"}

      deployed != nil and ancestor?(root, commit, deployed) ->
        {:waiting, "#{short(commit)} is older than the staged #{short(deployed)}"}

      reason = held(root) ->
        {:waiting, reason}

      reason = paused(root) ->
        {:waiting, reason}

      true ->
        staging = config[:staging]
        opts = Keyword.merge(opts, now: opts[:now] || DateTime.utc_now(), push: config[:push])
        result = deploy(root, commit, staging[:host] || "serve", staging, opts)
        serve_row(root, commit, result)
        result
    end
  end

  defp ancestor?(root, commit, ref),
    do: match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", commit, ref]))

  # The verdict row of the deploy, as the row of a gate is: the tree it judged and the failed step.
  defp serve_row(root, commit, result) do
    tree = Git.run!(root, ["rev-parse", commit <> "^{tree}"])

    {status, failed} =
      case result do
        {:deployed, _} ->
          {"ok", []}

        {:failed, %{step: step}} ->
          {"failed", [%{"step" => step, "finding" => "the deploy failed"}]}
      end

    Verdicts.record(root, %{
      tree: tree,
      gate: "serve",
      status: status,
      commit: commit,
      failed: failed
    })
  end

  # The rule of `coding-loop/FR-045`, cheapest first; `prepush/3` runs last
  # because it may grade the head.
  defp stable(root, head, staging, now, out_of_turn) do
    deployed = Git.commit(root, @ref)

    cond do
      reason = held(root) ->
        {:wait, reason}

      reason = paused(root) ->
        {:wait, reason}

      change = reverting(root) ->
        {:wait, "the revert of #{change} has not landed"}

      change = landing(root) ->
        {:wait, "the landing of #{change} is in progress"}

      deployed != nil and not new?(root, deployed, head) ->
        {:wait, "nothing landed since staging's #{short(deployed)}"}

      wait = if(!out_of_turn, do: quiet(root, head, staging[:quiet_minutes] || 30, now)) ->
        {:wait, wait}

      true ->
        :ok
    end
  end

  defp paused(root) do
    Enum.find_value(active(root, "all"), fn hold ->
      "the base is paused by #{hold.by}: #{hold.reason}"
    end)
  end

  defp new?(root, deployed, head),
    do: Git.run!(root, ["rev-list", "--count", deployed <> ".." <> head]) != "0"

  # A revert (`coding-loop/FR-044`) is in progress from its `revert_started`
  # event until a `revert_landed` event of the same change follows.
  defp reverting(root),
    do:
      open_step(
        events(root, ["revert_started", "revert_landed"]),
        "revert_started",
        "revert_landed"
      )

  # A loop lands from its `archived` event until its `landed` event; a loop
  # that parks instead gets an outcome and stops being live.
  defp landing(root) do
    case Loop
         |> Ash.Query.for_read(:live, %{repo_root: root})
         |> Ash.read!()
         |> Enum.map(& &1.id) do
      [] ->
        nil

      ids ->
        steps =
          Event
          |> Ash.Query.filter(loop_id in ^ids and kind in ["archived", "landed"])
          |> Ash.Query.sort(seq: :asc)
          |> Ash.read!()
          |> Enum.group_by(& &1.loop_id)

        Enum.find_value(ids, &open_step(Map.get(steps, &1, []), "archived", "landed"))
    end
  end

  defp open_step(events, open, close) do
    events
    |> Enum.filter(&(&1.kind in [open, close]))
    |> Enum.reduce(%{}, &Map.put(&2, &1.change, &1.kind))
    |> Enum.find_value(fn {change, kind} ->
      if kind == open, do: change || "an unnamed change"
    end)
  end

  # The window runs from the last landing: the newest `landed` event, or the
  # head's commit time when that is later (a person pushed it).
  defp quiet(root, head, minutes, now) do
    committed =
      root
      |> Git.run!(["log", "-1", "--format=%cI", head])
      |> DateTime.from_iso8601()
      |> elem(1)

    last =
      root
      |> events(["landed"])
      |> Enum.map(& &1.inserted_at)
      |> Enum.concat([committed])
      |> Enum.max(DateTime)

    since = DateTime.diff(now, last, :minute)

    if since < minutes,
      do: "the quiet window: the last landing was #{since} of #{minutes} minutes ago"
  end

  # The `prepush` verdict on the head's tree; with none recorded, `prepush`
  # runs in the prepared scratch worktree at the head, apart from the tick,
  # and a later tick reads the verdict it recorded (`coding-loop/FR-320`). A
  # `precommit` or `handback` verdict on the same tree does not count.
  defp prepush(root, head, opts) do
    tree = Git.run!(root, ["rev-parse", head <> "^{tree}"])

    case Verdicts.fetch(root, tree, @gate) do
      %{"status" => "ok"} -> :ok
      %{"status" => _} -> {:wait, red(head)}
      nil -> grade(root, head, tree, opts)
    end
  end

  defp red(head),
    do: "#{@gate} failed on #{short(head)}'s tree; mix gatehouse.run #{@gate} names the findings"

  defp running(head), do: {:wait, "#{@gate} runs on #{short(head)}"}

  # One grade per candidate: a grade of this head still running is waited on,
  # and a grade of an older head of the same root is stopped.
  defp grade(root, head, tree, opts) do
    cond do
      grading?(root, head) ->
        running(head)

      (wait = backoff(root, head, opts[:now])) != :ok ->
        wait

      true ->
        cancel_older(root, head, opts)
        start_grade(root, head, tree, opts)
        running(head)
    end
  end

  @doc false
  @spec grader(Path.t(), String.t()) :: pid() | nil
  def grader(root, head) do
    case :global.whereis_name({__MODULE__, root, head}) do
      :undefined -> nil
      pid -> pid
    end
  end

  defp grading?(root, head), do: grader(root, head) != nil

  defp start_grade(root, head, tree, opts) do
    name = {__MODULE__, root, head}
    started = self()

    {:ok, pid} =
      Task.start(fn ->
        registered = :global.register_name(name, self())
        send(started, {:grade_registered, self()})
        if registered == :yes, do: run_grade(root, head, tree, opts)
      end)

    receive do
      {:grade_registered, ^pid} -> :ok
    after
      5_000 -> :ok
    end
  end

  defp run_grade(root, head, tree, opts) do
    with {:ok, dir} <- prepare(root, head, opts),
         {:ok, check} <- graded(root, dir, head, opts) do
      failed =
        for f <- Map.get(check, :findings, []), do: %{"step" => f.step, "finding" => f.message}

      :ok =
        Verdicts.record(root, %{
          tree: tree,
          gate: @gate,
          status: if(check.passed, do: "ok", else: "failed"),
          commit: head,
          failed: failed
        })
    else
      {:ungraded, reason, output} -> ungraded(root, head, reason, output)
    end
  rescue
    error -> ungraded(root, head, "#{@gate} stopped", Exception.message(error))
  end

  defp cancel_older(root, head, opts) do
    for {__MODULE__, ^root, older} = name <- :global.registered_names(), older != head do
      with pid when is_pid(pid) <- :global.whereis_name(name), do: Process.exit(pid, :kill)
      :global.unregister_name(name)
      stop_unit(older, opts[:scope])
    end

    :ok
  end

  # The scope unit of a stopped grade (`deployment/FR-349`) outlives its caller.
  defp stop_unit(_head, nil), do: :ok

  defp stop_unit(head, systemd_run) do
    systemctl = Path.join(Path.dirname(systemd_run), "systemctl")

    System.cmd(systemctl, ["--user", "stop", "lagrange-gate-#{short(head)}-*"],
      stderr_to_stdout: true
    )

    :ok
  rescue
    _ -> :ok
  end

  # The scratch worktree at its fixed path, prepared as a warm slot is: from the seed of
  # its lock key under `:warm`, offline when that is whole, its cost recorded
  # (`coding-loop/FR-447`, `coding-loop/FR-451`).
  defp prepare(root, head, opts) do
    dir = scratch(root, head, opts)

    case Worktree.warm(root, dir, cmd: opts[:cmd], warm: opts[:warm]) do
      :ok ->
        {:ok, dir}

      {:error, {:prepare, step, out}} ->
        {:ungraded, "preparing the scratch worktree failed at `mix #{step}`", out}
    end
  end

  # A run that names no failing step, or ended `environment`, graded nothing. With
  # `:scope` the run is a scope unit of its own in the run slice (`deployment/FR-349`).
  defp graded(root, dir, head, opts) do
    scope =
      if exe = opts[:scope],
        do: [scope: {exe, "lagrange-gate-#{short(head)}-#{System.os_time(:second)}"}],
        else: []

    # coding-loop/FR-729: the prepush runs on the seat that finishes first, and on the
    # profile's verify host when it names one.
    grade =
      opts[:grade] ||
        fn dir ->
          check = Gate.on_host(opts[:check] || (&Gate.check/4), profile(root, opts))
          check.(dir, @gate, opts[:base] || "main", [route: true] ++ scope)
        end

    check = grade.(dir)

    cond do
      check.passed ->
        {:ok, check}

      check[:environment] == :harness ->
        {:ungraded, "#{@gate} ended before any step ran", check[:tail] || ""}

      kind = check[:environment] ->
        {:ungraded, "#{@gate} could not run on this machine (#{kind})", check[:fix] || ""}

      Map.get(check, :failing, []) == [] ->
        {:ungraded, "#{@gate} ended before any step ran",
         Enum.map_join(Map.get(check, :findings, []), "\n", & &1.message)}

      true ->
        {:ok, check}
    end
  end

  defp profile(root, opts) do
    with :error <- Keyword.fetch(opts, :profile),
         {:ok, profile} <- HostProfile.load(root) do
      profile
    else
      {:ok, profile} -> profile
      {:error, _} -> nil
    end
  end

  defp ungraded(root, head, reason, output) do
    said = output |> String.split("\n", trim: true) |> List.last()
    reason = if said, do: "#{reason}: #{String.trim(said)}", else: reason

    event(root, "staging_not_graded", %{
      "commit" => head,
      "reason" => reason,
      "output" => tail(output)
    })

    {:wait,
     "#{reason}; no verdict is recorded for #{short(head)}'s tree and the next try follows a backoff"}
  end

  # The next try at a head's ungraded run waits 5 minutes after the first
  # one, doubling with each further one up to an hour.
  defp backoff(root, head, now) do
    tries =
      for e <- events(root, ["staging_not_graded"]), e.data["commit"] == head, do: e

    if tries == [] do
      :ok
    else
      last = Enum.max_by(tries, & &1.inserted_at, DateTime)
      minutes = min(@backoff * 2 ** (length(tries) - 1), @backoff_cap)
      next = DateTime.add(last.inserted_at, minutes * 60, :second)

      if DateTime.compare(now, next) == :lt,
        do:
          {:wait,
           "#{last.data["reason"]}; the next try of #{short(head)} is at #{Calendar.strftime(next, "%Y-%m-%d %H:%M")} UTC"},
        else: :ok
    end
  end

  @doc "Why staging deploys are held in `root`, or nil."
  @spec held(Path.t()) :: String.t() | nil
  def held(root) do
    Enum.find_value(active(root), fn hold ->
      "the hold #{@hold} set by #{hold.by}: #{hold.reason}; lift it with mix lagrange.loop resume --staging"
    end)
  end

  @doc "Sets the hold `staging` in `root` for `by`, the person or the orchestrator."
  @spec pause(Path.t(), String.t(), String.t()) :: :ok
  def pause(root, by, reason) do
    hold!(root, by, reason)
    event(root, "staging_paused", %{"by" => by, "reason" => reason})
    :ok
  end

  @doc "Lifts the hold `staging` in `root` for `by`; `{:ok, holds lifted}`."
  @spec resume(Path.t(), String.t()) :: {:ok, non_neg_integer()}
  def resume(root, by) do
    holds = active(root)
    Enum.each(holds, &Ash.update!(&1, %{lifted_by: by}, action: :lift))
    event(root, "staging_resumed", %{"by" => by, "lifted" => length(holds)})
    {:ok, length(holds)}
  end

  @doc "The staging deploys, failures, holds and lifts of `root`, one line each, oldest first."
  @spec log(Path.t()) :: String.t()
  def log(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(like(kind, "staging_%"))
    |> Ash.read!()
    |> Enum.map_join("", fn e ->
      data =
        e.data
        |> Map.drop(["output"])
        |> Enum.sort()
        |> Enum.map_join(" ", fn {k, v} ->
          "#{k}=#{if is_binary(v), do: v, else: JSON.encode!(v)}"
        end)

      "#{e.seq} #{e.kind} #{data}\n"
    end)
  end

  defp active(root, target \\ @hold) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target == ^target and (is_nil(repo_root) or repo_root == ^root))
    |> Ash.read!()
  end

  defp events(root, kinds) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind in ^kinds)
    |> Ash.read!()
  end

  defp deploy(root, head, host, staging, opts) do
    dir = scratch(root, head, opts)
    run = opts[:cmd] || (&cmd/3)
    env = Git.runner_env()
    deployed = Git.commit(root, @ref)

    release = staging[:release]
    product = staging[:deploy] || release
    argv = staging[:deploy] || ["mix", "host.deploy", "--host", host, "--json"]

    with {:ok, _} <- step(run, "deps", ["mix", "deps.get"], dir, env),
         {:ok, out} <- install(run, release, argv, dir, env),
         {:ok, smokes} <- smoke(run, staging[:smoke] || [], dir, env) do
      Git.run!(root, ["update-ref", @ref, head])

      tag =
        tag!(root, head, opts[:now], [
          "commit: #{head}",
          "digest: #{cond do
            release -> head
            product -> last_digest(out)
            true -> digest(out)
          end}",
          "called by: #{opts[:by] || "runner"}"
          | Enum.map(landed(root, deployed, head), &("landed: " <> &1)) ++
              Enum.map(smokes, fn {command, status} -> "smoke: #{command} exited #{status}" end)
        ])

      pushed = opts[:push] == true and push(root, tag)

      event(root, "staging_deployed", %{
        "commit" => head,
        "host" => host,
        "tag" => tag,
        "pushed" => pushed,
        "by" => opts[:by] || "runner"
      })

      {:deployed, %{commit: head}}
    else
      {:error, failure} ->
        rollback = if !product and rollback?(failure), do: rollback(run, host, dir, env)
        failed(root, head, Map.put(failure, :rollback, rollback))
    end
  end

  # The release setting (`coding-loop/FR-398`): the product's build, then the
  # loop host's installer on the built directory; no setting runs `argv`.
  defp install(run, nil, argv, dir, env), do: step(run, "deploy", argv, dir, env)

  defp install(run, release, _argv, dir, env) do
    env = env ++ release[:env]

    with {:ok, _} <- step(run, "build", release[:build], dir, env) do
      step(run, "serve", @serve ++ [release[:row], Path.join(dir, release[:dir])], dir, env)
    end
  end

  defp step(run, name, argv, dir, env) do
    case run.(argv, dir, env) do
      {out, 0} ->
        {:ok, out}

      {out, status} ->
        {:error, %{step: name, command: Enum.join(argv, " "), status: status, output: out}}
    end
  end

  defp smoke(run, commands, dir, env) do
    Enum.reduce_while(commands, {:ok, []}, fn command, {:ok, done} ->
      case run.(["sh", "-c", command], dir, env) do
        {_out, 0} ->
          {:cont, {:ok, done ++ [{command, 0}]}}

        {out, status} ->
          {:halt, {:error, %{step: "smoke", command: command, status: status, output: out}}}
      end
    end)
  end

  # The `digest` item of `mix host.deploy --json`, one JSON object per line.
  defp digest(out) do
    out
    |> String.split("\n", trim: true)
    |> Enum.find_value("unknown", fn line ->
      case JSON.decode(line) do
        {:ok, %{"item" => "digest", "detail" => digest}} -> digest
        _other -> nil
      end
    end)
  end

  # The product command's last output line when it reads `digest VALUE`.
  defp last_digest(out) do
    case out |> String.split("\n", trim: true) |> List.last() do
      "digest " <> value -> String.trim(value)
      _other -> "none"
    end
  end

  # The changes landed between the previous staging deploy and `head`, by
  # their `landed` events; with none recorded, the commits' subjects.
  defp landed(root, deployed, head) do
    range = if deployed, do: deployed <> ".." <> head, else: head
    commits = root |> Git.run!(["rev-list", range]) |> String.split("\n", trim: true)

    changes =
      for e <- events(root, ["landed"]),
          e.data["merge"] in commits,
          uniq: true,
          do: e.change

    if changes == [],
      do:
        root
        |> Git.run!(["log", "-#{@tail}", "--format=%s", range])
        |> String.split("\n", trim: true),
      else: changes
  end

  # `staging-YYYY-MM-DD-N`, N one past the day's highest.
  defp tag!(root, head, now, lines) do
    day = "staging-" <> Calendar.strftime(now, "%Y-%m-%d") <> "-"

    n =
      root
      |> Git.run!(["tag", "-l", day <> "*"])
      |> String.split("\n", trim: true)
      |> Enum.map(&(&1 |> String.replace_prefix(day, "") |> Integer.parse()))
      |> Enum.flat_map(fn
        {n, ""} -> [n]
        _other -> []
      end)
      |> Enum.max(fn -> 0 end)

    name = day <> Integer.to_string(n + 1)
    message = Enum.join(["staging deploy of #{short(head)}", "" | lines], "\n")
    Git.run!(root, ["tag", "-a", name, "-m", message, head], env: Git.runner_env())
    name
  end

  defp push(root, tag),
    do:
      match?(
        {:ok, _},
        Git.run(root, ["push", "origin", "#{@ref}:#{@ref}", "refs/tags/" <> tag],
          env: Git.runner_env()
        )
      )

  # Exit 3 of the deploy and a failed smoke leave the new release serving.
  defp rollback?(%{step: "smoke"}), do: true
  defp rollback?(%{step: "deploy", status: 3}), do: true
  defp rollback?(_failure), do: false

  defp rollback(run, host, dir, env) do
    {out, status} = run.(["mix", "host.rollback", "--host", host], dir, env)
    %{"status" => status, "output" => tail(out)}
  end

  defp failed(root, head, failure) do
    reason =
      "the staging deploy of #{short(head)} failed at #{failure.step}: `#{failure.command}` exited #{failure.status}"

    hold!(root, "runner", reason)

    data = %{
      "commit" => head,
      "step" => failure.step,
      "command" => failure.command,
      "status" => failure.status,
      "output" => tail(failure.output),
      "rollback" => failure.rollback
    }

    Inbox.open(root, %{
      kind: "staging",
      addressee: "orchestrator",
      reason: reason,
      evidence: "mix lagrange.loop log --staging",
      key: "staging:" <> head,
      data: data
    })

    event(root, "staging_failed", data)
    {:failed, %{commit: head, step: failure.step}}
  end

  defp hold!(root, by, reason),
    do:
      Ash.create!(
        Hold,
        %{repo_root: root, target: @hold, reason: reason, by: by, lifts: "resume --staging"},
        action: :place
      )

  defp tail(out),
    do: out |> String.split("\n", trim: true) |> Enum.take(-@tail) |> Enum.join("\n")

  # A detached checkout of `head` beside the loop's worktrees, made once and
  # moved on each deploy; ignored build output survives, so a deploy does not
  # fetch and compile every dependency again.
  defp scratch(root, head, opts) do
    dir =
      Path.join(
        opts[:worktrees] || Path.join(Path.dirname(root), Path.basename(root) <> ".loop"),
        "staging"
      )

    if File.exists?(Path.join(dir, ".git")) do
      Git.run!(dir, ["checkout", "-q", "--detach", "--force", head])
      Git.run!(dir, ["clean", "-q", "-fdx", "-e", "/deps", "-e", "/_build"])
    else
      File.mkdir_p!(Path.dirname(dir))
      Git.run!(root, ["worktree", "add", "-q", "--detach", dir, head])
    end

    dir
  end

  defp cmd([exe | args], dir, env),
    do: System.cmd(exe, args, cd: dir, env: env, stderr_to_stdout: true)

  defp event(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)

  defp short(sha), do: String.slice(sha, 0, 12)
end
