defmodule Lagrange.Loop.Steward.HandbackLand do
  @moduledoc """
  The steward lands the lanes its host's lane reports mark done
  (`lane_reports` of `Lagrange.Loop.HostProfile`): a report `NAME.report`
  whose last line is `NAME-DONE SHA`, for a `lane/NAME` of `origin` that
  `origin/main` does not hold, is landed.
  The outcome ends the report, so a report is acted on once per hand-back:
  `NAME-LANDED`, or on a first conflict a `Pass N: merge origin/main,
  resolve, push` section appended to `NAME.task`, the lane relaunched and
  `NAME-RELAUNCHED pass N`; a second conflict, a red or a failed relaunch opens one
  orchestrator item `lane_land:NAME` and ends it `NAME-LAND-REFUSED`. A report
  whose last line is `NAME-FAILED REASON` opens one orchestrator item
  `lane_failed:NAME` and ends `NAME-FAILED-SEEN`. A report the account cannot
  write is left out, and the pass goes on with the others.

  A lane is started by the `mix` argv its `NAME.launch` holds, else by the host
  profile's `lane_launch` with NAME added last, in the checkout at `root`
  (`coding-loop/FR-12475`).

  The landing runs apart from the rest (`coding-loop/FR-12474`), as it takes
  hours on a loaded host: `opts[:land]` true lands and does nothing else, false
  does all but land, and without it one call does both. One landing of a
  repository runs at a time, and its outcome is read from the reports.

  A lane the host killed (`coding-loop/FR-12441`) wrote no marker. The health
  probe's `lanes-ACCOUNT.txt` in `opts[:units]` names it, and it is started again
  the same way, its report ending `NAME-RELAUNCHED killed TIME`, so one kill
  starts it once. Killed again after two such starts in six hours, or not
  started, it opens `lane_killed:NAME` and ends `NAME-FAILED-SEEN`.

  A lane whose agent ended on a lost connection or an API error
  (`coding-loop/FR-12472`) is started again the same way, its marker
  `NAME-RELAUNCHED cut TIME` and its item `lane_cut:NAME`. The agent's record
  `NAME.jsonl` shows it, since the unit itself may end well. While the model does
  not answer, nothing is started and one item `lanes_cut` names the lanes.

  A lane that still works (`coding-loop/FR-12414`) is offered too: `lane/NAME`
  checked out in a worktree of the repository, its report unended, its tip
  ticking a task `origin/main` has open. The commit is shipped by its id, so
  the branch, its worktree and the report stay as they are; `NAME.offered`
  holds the last tip offered and its outcome.

  The steward's checkout need not be the one the lanes are worktrees of, so
  their branches are looked for in each of `opts[:checkouts]` too, the ones the
  loops of the repository run in, and a commit found there is fetched by path.

  Up to four lanes land as one batch (`coding-loop/FR-12438`), by the command the
  repository has: `mix lagrange.ship` in the platform, `mix gatehouse.hotfix.land`
  in a product. A landing the host had no room for says nothing of a lane, so
  its report and its offer stay as they are for the next pass. A red of several
  lanes that names none refuses none either (`coding-loop/FR-12464`): the next
  pass lands half as many, until the culprit lands alone.

  In the reports directory `last-landing-REPO.log` holds the output of the last
  landing, `landing-split-REPO` how many lanes the next one takes after such a
  red and `landing-later-REPO` the lanes left for later and since when, REPO
  the directory name of `root`; over an hour of it opens one orchestrator item
  `lane_land_later` (`coding-loop/FR-12461`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.Handback.Slot
  alias Gatehouse.OpenSpec.{LaneNew, Tasks}
  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.{Crashes, Git, Inbox, LaneReports, Spawn}

  # Under the 45 minutes the steward's unit gives a pass.
  @deadline 2_400_000
  @launch_deadline 300_000
  @batch 4
  # Exits that say nothing of a branch: another landing holds the repository, no check host can take the run.
  @later [4, 69, 75]
  @busy ~r/the host is busy|waited \d+ s for|under the \d+ MB of/
  @pushed ~r/^landed \S+\.\.(\S+)/m
  @idle_hours 6
  @restarts 2
  @restart_hours 6
  # A record this young may belong to an agent its wrapper is about to start; one this old, to a lane nobody waits for.
  @cut_s 120..86_400
  @record_bytes 64 * 1024
  @log_bytes 256 * 1024
  @wait_s 3600

  @doc """
  Acts on the done reports in `dir` for the repository at `root`; the
  `{name, outcome}` of each. Options: `:land` (above), `:deadline` (the
  landing's, in milliseconds), `:lane_launch`, `:ship` and `:launch` (the verbs),
  `:alert` and `:close` (the item's opener and closer), `:config`,
  `:checkouts` (the lanes' other checkouts; an item is opened under the
  first), `:units` (the health probe's directory), `:egress` (whether the
  model answers), `:now`.
  """
  @spec check(Path.t(), Path.t() | nil, keyword()) :: [{String.t(), String.t()}]
  def check(root, dir, opts \\ [])
  def check(_root, nil, _opts), do: []

  def check(root, dir, opts) do
    Git.run(root, ["fetch", "-q", "origin"])

    if(opts[:land] == true, do: [], else: answer_lost(root, dir, opts)) ++
      if opts[:land] == false, do: [], else: land(root, dir, opts)
  end

  defp answer_lost(root, dir, opts) do
    restart_lost(root, dir, opts) ++
      for {name, why} <- failed(dir),
          ours?(root, name, opts),
          do: seen(root, dir, {name, why}, opts)
  end

  defp land(root, dir, opts) do
    {held, done} =
      for({name, sha} <- done(dir), ref = shippable(root, name, sha, opts), do: {name, sha, ref})
      |> Enum.reject(fn {name, sha, _ref} -> batched?(root, dir, name, sha, opts) end)
      |> Enum.split_with(fn {_name, sha, _ref} -> landed?(root, sha) end)

    working = for {name, tip} <- working(root, dir, opts), do: {name, tip, tip}
    outcomes = (done ++ working) |> Enum.take(batch(root, dir)) |> ship_all(root, dir, opts)

    waiting(
      root,
      dir,
      for({name, _, ref} <- done ++ working, outcomes[ref] == :later, do: name),
      opts
    )

    ended =
      for({name, sha, _ref} <- held, do: {name, finish(root, dir, name, {:landed, sha}, opts)}) ++
        for {name, sha, ref} <- done,
            outcome = outcomes[ref],
            outcome != :later,
            # A lane that handed back again meanwhile is the next landing's.
            last_done(Path.join(dir, name <> ".report"), name) == sha do
          {name, finish(root, dir, name, ended(root, dir, name, ref, outcome, opts), opts)}
        end

    offered =
      for {name, tip, _ref} <- working, outcome = outcomes[tip], outcome != :later do
        line = line(outcome)
        File.write!(Path.join(dir, name <> ".offered"), "#{tip} #{line}\n")
        {name, line}
      end

    ended ++ offered
  end

  defp restart_lost(root, dir, opts) do
    lost = killed(root, dir, opts) ++ (root |> cut(dir, opts) |> answered(root, opts))

    for lane <- lost |> Enum.sort() |> Enum.uniq_by(&elem(&1, 1)) |> Enum.take(@batch),
        do: restart(root, dir, lane, opts)
  end

  defp killed(root, dir, opts) do
    for units when is_binary(units) <- [opts[:units]],
        path <- Path.wildcard(Path.join(units, "lanes-*.txt")),
        {:ok, text} <- [File.read(path)],
        line <- String.split(text, "\n", trim: true),
        [_, name, at, why] <- [Regex.run(~r/^lane-([\w.-]+)\.service (\d+) (.+)$/, line)],
        Crashes.unit_class(nil, why) == "platform",
        report = to_start(root, dir, name, "killed #{at}", opts),
        do: {String.to_integer(at), name, "killed", why, report}
  end

  defp cut(root, dir, opts) do
    now = DateTime.to_unix(now(opts))

    for path <- Path.wildcard(Path.join(dir, "*.jsonl")),
        {:ok, %{mtime: at, size: size}} <- [File.stat(path, time: :posix)],
        (now - at) in @cut_s,
        why = api_error(path, size),
        name = Path.basename(path, ".jsonl"),
        report = to_start(root, dir, name, "cut #{at}", opts),
        do: {at, name, "cut", why, report}
  end

  # The words of the API error the agent's record ends in, nil for any other end.
  defp api_error(path, size) do
    from = max(size - @record_bytes, 0)

    with {:ok, tail} <- File.open(path, [:read], &:file.pread(&1, from, @record_bytes)),
         {:ok, bytes} <- tail,
         last when is_binary(last) <- bytes |> String.split("\n", trim: true) |> List.last(),
         {:ok, %{"type" => "result", "is_error" => true, "terminal_reason" => "api_error"} = end_} <-
           JSON.decode(last) do
      "#{end_["result"] || "API Error"}" |> String.replace(~r/\s+/, " ") |> String.slice(0, 300)
    else
      _ -> nil
    end
  end

  defp answered([], _root, _opts), do: []

  defp answered(cut, root, opts) do
    case (opts[:egress] || (&Cli.egress/0)).() do
      :ok ->
        close(root, opts, "lanes_cut")
        cut

      {:error, why} ->
        names = cut |> Enum.map(&elem(&1, 1)) |> Enum.sort()

        alert(root, opts, %{
          kind: "alert",
          addressee: "orchestrator",
          key: "lanes_cut",
          reason:
            "the lanes #{Enum.join(names, ", ")} lost the model and start again once it answers: #{why}",
          data: %{"lanes" => names}
        })

        []
    end
  end

  # The report of our lane at work that was not started for this `loss` yet.
  defp to_start(root, dir, name, loss, opts) do
    report = unended(dir, name)
    if report && not (report =~ "-RELAUNCHED #{loss}\n") && ours?(root, name, opts), do: report
  end

  # The report of a lane at work, empty when it wrote none yet; nil for one that ended or the account cannot write.
  defp unended(dir, name) do
    path = Path.join(dir, name <> ".report")

    if LaneReports.last(dir, "lane/" <> name) in [nil, "RELAUNCHED"] do
      case File.stat(path) do
        {:ok, %{access: :read_write}} -> File.read!(path)
        {:error, :enoent} -> ""
        _ -> nil
      end
    end
  end

  defp restart(root, dir, {at, name, loss, why, report}, opts) do
    starts =
      for [_, then] <- Regex.scan(~r/-RELAUNCHED (?:killed|cut) (\d+)$/m, report),
          at - String.to_integer(then) < @restart_hours * 3600,
          do: then

    marker = "#{name}-RELAUNCHED #{loss} #{at}"

    started =
      if length(starts) < @restarts do
        # A lost lane may have left half a line.
        gap = if report == "" or String.ends_with?(report, "\n"), do: "", else: "\n"
        append(dir, name, gap <> marker)

        case File.write(Path.join(dir, name <> ".task"), go_on(name, loss, why), [:append]) do
          :ok -> start(root, dir, name, opts)
          {:error, why} -> {:error, "#{name}.task does not open: #{why}"}
        end
      else
        {:error, "it was started again twice in #{@restart_hours} hours"}
      end

    case started do
      :ok ->
        {name, marker}

      {:error, reason} ->
        item(root, opts, "lane_#{loss}", name, "lane #{name} was #{loss} (#{why}) and #{reason}")
        {name, append(dir, name, "#{name}-FAILED-SEEN #{loss} #{at}: #{reason}")}
    end
  end

  defp go_on(name, loss, why) do
    """

    ## Go on: the lane was #{loss}

    The lane did not end by itself: #{why} The worktree holds what the lane had, uncommitted work
    included. Read `git status` and the log of lane/#{name}, go on from there, and end the report with a
    new `#{name}-DONE <tip>` line.
    """
  end

  defp working(root, dir, opts) do
    hours = opts[:config][:claim_lapse_hours] || @idle_hours
    since = System.os_time(:second) - hours * 3600
    format = "%(refname:lstrip=3)%09%(objectname)%09%(committerdate:unix)%09%(worktreepath)"

    for tree <- trees(root, opts),
        line <-
          lines(tree, trust(tree) ++ ["for-each-ref", "--format=" <> format, "refs/heads/lane/"]),
        [name, tip, at, <<_, _::binary>>] <- [String.split(line, "\t")],
        String.to_integer(at) > since,
        File.exists?(Path.join(dir, name <> ".report")),
        not LaneReports.finished?(dir, "lane/" <> name),
        not offered?(dir, name, tip),
        fetched?(root, tree, name, tip),
        not landed?(root, tip),
        not batched?(root, dir, name, tip, opts),
        ticks?(root, tip),
        do: {name, tip}
  end

  # A recent branch no lane reports on holds the commit: someone lands it in a batch of
  # their own (`coding-loop/FR-12493`), and it is offered again when that branch grows old.
  defp batched?(root, dir, name, sha, opts) do
    hours = opts[:config][:claim_lapse_hours] || @idle_hours
    since = System.os_time(:second) - hours * 3600
    format = "--format=%(refname:lstrip=4)%09%(committerdate:unix)"
    refs = lines(root, ["for-each-ref", "--contains", sha, format, "refs/remotes/origin/lane/"])

    not landed?(root, sha) and
      Enum.any?(refs, fn line ->
        [branch, at] = String.split(line, "\t")

        branch != name and String.to_integer(at) > since and
          not File.exists?(Path.join(dir, branch <> ".report"))
      end)
  end

  defp trees(root, opts),
    do: Enum.uniq([root | Enum.filter(opts[:checkouts] || [], &File.dir?/1)])

  # Another account's checkout: git reads it only when it is named as trusted.
  defp trust(tree),
    do: ["-c", "safe.directory=" <> tree, "-c", "safe.directory=" <> Path.join(tree, ".git")]

  defp fetched?(root, root, _name, _tip), do: true

  defp fetched?(root, tree, name, tip) do
    pack = Enum.join(["git" | trust(tree)] ++ ["upload-pack"], " ")
    fetch = ["fetch", "-q", "--no-tags", "--upload-pack", pack, tree, "refs/heads/lane/" <> name]

    match?({:ok, _}, Git.run(root, fetch)) and
      match?({:ok, _}, Git.run(root, ["cat-file", "-e", tip <> "^{commit}"]))
  end

  defp offered?(dir, name, tip) do
    case File.read(Path.join(dir, name <> ".offered")) do
      {:ok, text} -> String.starts_with?(text, tip)
      _ -> false
    end
  end

  defp ticks?(root, tip) do
    root
    |> lines(["diff", "--name-only", "origin/main...#{tip}", "--", "openspec/changes/*/tasks.md"])
    |> Enum.any?(&(ticked(root, tip, &1) -- ticked(root, "origin/main", &1) != []))
  end

  defp ticked(root, ref, path) do
    case Git.run(root, ["show", "#{ref}:#{path}"]) do
      {:ok, body} -> for %{id: id, box: :ticked} <- Tasks.parse(body), do: id
      _ -> []
    end
  end

  defp lines(root, args) do
    case Git.run(root, args) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      _ -> []
    end
  end

  defp line({:landed, sha}), do: "landed #{sha}"
  defp line({:conflict, paths}), do: "refused: conflicts with main in #{paths}"
  defp line({:refused, why}), do: "refused: #{why}"

  defp done(dir) do
    for path <- Path.wildcard(Path.join(dir, "*.report")),
        name = Path.basename(path, ".report"),
        sha = last_done(path, name),
        sha != nil,
        do: {name, sha}
  end

  defp failed(dir) do
    for path <- Path.wildcard(Path.join(dir, "*.report")),
        name = Path.basename(path, ".report"),
        [_, why] <- [last_match(path, ~r/^#{Regex.escape(name)}-FAILED\s+(.+)/)],
        do: {name, why}
  end

  defp last_match(path, regex) do
    with {:ok, %{access: :read_write}} <- File.stat(path),
         {:ok, text} <- File.read(path),
         last when is_binary(last) <- text |> String.split("\n", trim: true) |> List.last() do
      Regex.run(regex, last)
    else
      _ -> nil
    end
  end

  defp seen(root, dir, {name, why}, opts) do
    item(root, opts, "lane_failed", name, "lane #{name} handed back failed: #{why}")
    {name, append(dir, name, name <> "-FAILED-SEEN")}
  end

  defp last_done(path, name) do
    case last_match(path, ~r/^#{Regex.escape(name)}-DONE\s+([0-9a-f]{7,40})\b/) do
      [_, sha] -> sha
      _ -> nil
    end
  end

  # What `mix lagrange.ship` takes for a done lane: its branch of `origin`, else
  # its commit from the checkout that has the branch, else nil.
  defp shippable(root, name, sha, opts) do
    cond do
      Git.ancestor?(root, sha, "origin/lane/" <> name) -> "lane/" <> name
      Enum.any?(holders(root, name, opts), &fetched?(root, &1, name, sha)) -> sha
      ref?(root, "origin/lane/" <> name) -> "lane/" <> name
      true -> nil
    end
  end

  # A lane that failed may never have pushed its branch.
  defp ours?(root, name, opts),
    do: ref?(root, "origin/lane/" <> name) or holders(root, name, opts) != []

  defp holders(root, name, opts),
    do: Enum.filter(trees(root, opts), &ref?(&1, "refs/heads/lane/" <> name))

  defp ref?(tree, ref),
    do: match?({:ok, _}, Git.run(tree, trust(tree) ++ ["rev-parse", "--verify", "-q", ref]))

  defp landed?(root, sha),
    do: match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", sha, "origin/main"]))

  defp ended(root, dir, name, _ref, {:conflict, paths}, opts),
    do: conflict(root, dir, name, paths, opts)

  defp ended(_root, _dir, _name, ref, {:refused, why}, _opts),
    do: {:refused, "#{ref} did not land: #{why}"}

  defp ended(_root, _dir, _name, _ref, landed, _opts), do: landed

  # One landing of all `lanes`, and what it says of each: REF => outcome.
  defp ship_all([], _root, _dir, _opts), do: %{}

  defp ship_all(lanes, root, dir, opts) do
    refs = for {_name, _sha, ref} <- lanes, do: ref
    deadline = opts[:deadline] || @deadline
    {out, status} = (opts[:ship] || (&ship(&1, &2, "mix", deadline))).(root, refs)
    names = for {name, _sha, _ref} <- lanes, do: name
    log = log(root, dir)
    kept = binary_part(out, byte_size(out), -min(byte_size(out), @log_bytes))
    head = "#{DateTime.to_iso8601(now(opts))} #{Enum.join(names, " ")}: exit #{status}\n"
    File.write(log, [head, kept])
    File.chmod(log, 0o644)
    refs |> Map.new(&{&1, outcome(out, status, Regex.escape(&1))}) |> narrow(root, dir)
  end

  # A red naming no lane does not say which of several broke it; one landing is all a pass has time for.
  defp narrow(outcomes, root, dir) do
    red = for {ref, {:red, _}} <- outcomes, do: ref
    named? = Enum.any?(outcomes, &match?({_, {:refused, _}}, &1))

    if match?([_, _ | _], red) and not named? do
      File.write!(split(root, dir), "#{div(length(red) + 1, 2)}")
      Map.merge(outcomes, Map.from_keys(red, :later))
    else
      if Enum.any?(outcomes, &(elem(&1, 1) != :later)), do: File.rm(split(root, dir))

      Map.new(outcomes, fn
        {ref, {:red, why}} -> {ref, {:refused, why}}
        other -> other
      end)
    end
  end

  defp batch(root, dir) do
    case File.read(split(root, dir)) do
      {:ok, size} -> String.to_integer(size)
      _ -> @batch
    end
  end

  defp split(root, dir), do: Path.join(dir, "landing-split-#{Path.basename(root)}")

  defp log(root, dir), do: Path.join(dir, "last-landing-#{Path.basename(root)}.log")
  defp now(opts), do: opts[:now] || DateTime.utc_now()

  # Keeps since when each of `names` waits for room on the host.
  defp waiting(root, dir, names, opts) do
    path = Path.join(dir, "landing-later-" <> Path.basename(root))
    now = DateTime.to_unix(now(opts))
    before = since(path)
    waits = Map.new(names, &{&1, before[&1] || now})
    if waits != before, do: File.write!(path, for({name, at} <- waits, do: "#{name} #{at}\n"))
    long = for {name, at} <- waits, now - at > @wait_s, do: name

    cond do
      long != [] ->
        log = log(root, dir)
        minutes = div(now - (waits |> Map.values() |> Enum.min()), 60)

        alert(root, opts, %{
          kind: "alert",
          addressee: "orchestrator",
          key: "lane_land_later",
          reason:
            "the landing of #{Enum.join(long, ", ")} was left for later for #{minutes} min: #{tail("#{elem(File.read(log), 1)}")}; see #{log}",
          data: %{"lanes" => long, "log" => log}
        })

      Enum.any?(before, fn {_name, at} -> now - at > @wait_s end) ->
        close(root, opts, "lane_land_later")

      true ->
        :ok
    end
  end

  defp since(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            [name, at] <- [String.split(line, " ")],
            into: %{},
            do: {name, String.to_integer(at)}

      _ ->
        %{}
    end
  end

  # A branch named red or conflicting is so even when an earlier line of the batch had it merged.
  defp outcome(out, status, ref) do
    red = found(out, ~r/^(?:RED|red:) #{ref}:?\s+(.+(?:\n  .*)*)$/m)

    cond do
      paths = found(out, ~r/^(?:CONFLICT |  )#{ref}: (.+)$/m) ->
        {:conflict, paths}

      sha = found(out, ~r/^landed: #{ref} at (\S+)/m) ->
        {:landed, sha}

      out =~ ~r/^HELD #{ref}$/m ->
        {:landed, "main"}

      out =~ ~r/^MERGED #{ref}$/m and out =~ @pushed ->
        {:landed, found(out, @pushed)}

      # A step waits for room now and says so, and may prove the branch red after it.
      red && not (red =~ @busy) ->
        {:refused, red |> String.split("\n") |> hd() |> String.slice(0, 300)}

      status in @later or out =~ @busy ->
        :later

      true ->
        {:red, tail(out)}
    end
  end

  defp found(out, regex) do
    case Regex.run(regex, out) do
      [_, text] -> text
      nil -> nil
    end
  end

  @doc """
  Lands `refs`, branches or commits, on `main` of the repository at `root`: its output and exit status.
  The platform has `mix lagrange.ship`; a product lands by `mix gatehouse.hotfix.land`, in a worktree of its
  own, since that command leaves the checkout it runs in at the merged commit. `mix` is the executable,
  killed after `deadline` milliseconds. While one landing of the repository runs, another ends with 4.
  """
  @spec ship(Path.t(), [String.t()], String.t(), pos_integer()) :: {String.t(), non_neg_integer()}
  def ship(root, refs, mix \\ "mix", deadline \\ @deadline) do
    case take(root) do
      :ok ->
        try do
          if File.regular?(Path.join(root, "ops/lib/ship.ex")),
            do: mix(mix, root, ["lagrange.ship" | refs], deadline),
            else:
              aside(
                root,
                &mix(mix, &1, ["gatehouse.hotfix.land", "--remote", "origin" | refs], deadline)
              )
        after
          File.rm(lock(root))
        end

      :busy ->
        {"another landing holds #{lock(root)}; run this again", 4}
    end
  end

  @doc "Whether a landing of the repository at `root` runs."
  @spec landing?(Path.t()) :: boolean()
  def landing?(root) do
    with :ok <- take(root) do
      File.rm(lock(root))
      false
    else
      :busy -> true
    end
  end

  defp take(root) do
    File.mkdir_p!(Path.dirname(lock(root)))
    Slot.lock(lock(root))
  end

  defp lock(root), do: LaneNew.default_dir(root, "land") <> ".lock"

  defp aside(root, fun) do
    dir = LaneNew.default_dir(root, "land")
    clear(root, dir)

    case Git.run(root, ["worktree", "add", "-q", "--force", "--detach", dir, "origin/main"]) do
      {:ok, _} ->
        try do
          {out, status} = fun.(dir)

          if status == 0 or File.dir?(dir),
            do: {out, status},
            else:
              {"the landing's worktree #{dir} was removed while it ran; run this again\n#{out}",
               75}
        after
          clear(root, dir)
        end

      {:error, why} ->
        {"the worktree #{dir} was not made: #{inspect(why)}", 75}
    end
  end

  defp clear(root, dir) do
    Git.run(root, ["worktree", "remove", "--force", dir])
    File.rm_rf!(dir)
    Git.run(root, ["worktree", "prune"])
  end

  defp mix(mix, dir, args, deadline),
    do:
      Spawn.cmd(mix, args,
        cd: dir,
        env: [{"MIX_ENV", "test"}, {"LAGRANGE_MIX_CLASS", "land"} | identity(dir)],
        stderr_to_stdout: true,
        deadline: deadline
      )

  # A system account has no name of its own, and git writes no merge without one.
  defp identity(dir) do
    case Git.run(dir, ["var", "GIT_COMMITTER_IDENT"]) do
      {:ok, _} ->
        []

      {:error, _} ->
        for role <- ~w(AUTHOR COMMITTER),
            {part, value} <- [NAME: "lagrange-steward", EMAIL: "lagrange-steward@localhost"],
            do: {"GIT_#{role}_#{part}", value}
    end
  end

  defp conflict(root, dir, name, paths, opts) do
    report = Path.join(dir, name <> ".report")

    passes =
      Regex.scan(~r/^#{Regex.escape(name)}-RELAUNCHED pass/m, File.read!(report)) |> length()

    pass = passes + 2

    if passes > 0 do
      {:refused, "lane/#{name} conflicts with main again after pass #{pass - 1}: #{paths}"}
    else
      File.write!(Path.join(dir, name <> ".task"), section(name, pass, paths), [:append])

      case start(root, dir, name, opts) do
        :ok -> {:relaunched, pass}
        {:error, why} -> {:refused, "lane/#{name} conflicts with main and #{why}: #{paths}"}
      end
    end
  end

  defp section(name, pass, paths) do
    """

    ## Pass #{pass}: merge origin/main, resolve, push

    The landing of lane/#{name} refused the hand-back on a conflict with main in #{paths}.
    Merge current origin/main into lane/#{name}, resolve each conflict keeping both sides' intent,
    compile and run the focused tests of the files you resolved, commit, push lane/#{name}, and end
    the report with a new `#{name}-DONE <tip>` line.
    """
  end

  defp start(root, dir, name, opts),
    do: (opts[:launch] || (&launch(&1, &2, &3, opts[:lane_launch]))).(root, dir, name)

  defp launch(root, dir, name, host) do
    with {:ok, [program | args]} <- command(dir, name, host),
         {_, 0} <-
           Spawn.cmd(program, args, cd: root, stderr_to_stdout: true, deadline: @launch_deadline) do
      :ok
    else
      {:error, why} -> {:error, why}
      {out, status} -> {:error, "its relaunch exited #{status}: #{tail(out)}"}
    end
  end

  defp command(dir, name, host) do
    case {File.read(Path.join(dir, name <> ".launch")), host} do
      {{:ok, text}, _} ->
        case OptionParser.split(String.trim(text)) do
          [] -> {:error, "#{name}.launch is empty"}
          args -> {:ok, ["mix" | args]}
        end

      {_, [_ | _]} ->
        {:ok, host ++ [name]}

      _ ->
        {:error, "#{name}.launch names no launch and the host profile has no lane_launch"}
    end
  end

  defp finish(root, dir, name, outcome, opts) do
    line =
      case outcome do
        {:landed, sha} ->
          "#{name}-LANDED #{sha}"

        {:relaunched, pass} ->
          "#{name}-RELAUNCHED pass #{pass}"

        {:refused, why} ->
          item(root, opts, "lane_land", name, why, %{"log" => log(root, dir)})
          "#{name}-LAND-REFUSED #{why}"
      end

    append(dir, name, line)
  end

  defp append(dir, name, line) do
    File.write!(Path.join(dir, name <> ".report"), line <> "\n", [:append])
    line
  end

  defp item(root, opts, key, name, why, data \\ %{}) do
    alert(root, opts, %{
      kind: "alert",
      addressee: "orchestrator",
      key: "#{key}:#{name}",
      reason: why,
      data: Map.merge(%{"lane" => name, "branch" => "lane/" <> name}, data)
    })
  end

  defp alert(root, opts, attrs) do
    case opts[:alert] do
      nil ->
        Inbox.alert(board(root, opts), opts[:config], attrs)

      fun ->
        fun.(attrs)
    end
  end

  defp close(root, opts, key),
    do: (opts[:close] || (&Inbox.close(board(root, opts), &1))).(key)

  defp board(root, opts), do: List.first(trees(root, opts) -- [root], root)

  defp tail(out),
    do:
      out
      |> String.split("\n", trim: true)
      |> Enum.take(-3)
      |> Enum.join(" / ")
      |> String.slice(0, 300)
end
